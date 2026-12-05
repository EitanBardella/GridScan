import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';
import '../../core/utils/id_generator.dart';
import '../../data/repositories/repository_guard.dart';
import '../../data/services/image_filter_service.dart';
import '../../data/services/ocr_engine_service.dart';
import '../../data/services/processing_service.dart';
import '../../data/services/signature_store.dart';
import '../../data/services/scanner_engine_service.dart';
import '../../domain/domain.dart';
import 'core_providers.dart';
import 'document_providers.dart';
import 'settings_provider.dart';

export '../../data/services/processing_service.dart' show CapturedFrame, ScanRequest;

// -----------------------------------------------------------------------------
// Servicios
// -----------------------------------------------------------------------------

/// Plugins reales en Android/iOS y simulación en el resto (tests, escritorio).
final scannerEngineProvider = Provider<ScannerEngineService>(
  (ref) => ScannerEngineService.platformDefault(),
);

final imageFilterServiceProvider = Provider<ImageFilterService>(
  (ref) => ImageFilterService(storage: ref.watch(fileStorageServiceProvider)),
);

/// ML Kit en Android/iOS; sin motor (error legible) en tests y escritorio.
final ocrEngineProvider = Provider<OcrEngineService>((ref) {
  final service = OcrEngineService.platformDefault();
  ref.onDispose(service.dispose);
  return service;
});

final pdfEngineProvider = Provider<PdfEngineService>(
  (ref) => PdfEngineService.platformDefault(),
);

final signatureStoreProvider = Provider<SignatureStore>(
  (ref) => SignatureStore(storage: ref.watch(fileStorageServiceProvider)),
);

final processingServiceProvider = Provider<ProcessingService>(
  (ref) => ProcessingService(
    scanner: ref.watch(scannerEngineProvider),
    filters: ref.watch(imageFilterServiceProvider),
    storage: ref.watch(fileStorageServiceProvider),
    ocr: ref.watch(ocrEngineProvider),
    pdf: ref.watch(pdfEngineProvider),
  ),
);

// -----------------------------------------------------------------------------
// Modos de captura
// -----------------------------------------------------------------------------

/// Modos del selector de la cámara.
enum CaptureMode {
  document('Documento', DocumentKind.document, ScanRequest(maxPages: 20)),
  idCard('DNI / Tarjeta', DocumentKind.idCard, ScanRequest(maxPages: 2, isIdCard: true)),
  book('Libro', DocumentKind.book, ScanRequest(maxPages: 40)),
  batch('Lote', DocumentKind.document, ScanRequest(maxPages: 50));

  const CaptureMode(this.label, this.kind, this.request);

  final String label;
  final DocumentKind kind;

  /// Petición al escáner nativo para este modo.
  final ScanRequest request;

  /// Capturas necesarias para guardar automáticamente (`null` = manual).
  int? get autoFinishAt => switch (this) {
        CaptureMode.batch => null,
        CaptureMode.idCard => 2,
        _ => 1,
      };
}

class ScanSessionState {
  const ScanSessionState({
    this.mode = CaptureMode.document,
    this.captures = const [],
    this.busy = false,
  });

  final CaptureMode mode;

  /// Imágenes capturadas o importadas en esta sesión, pendientes de guardar.
  final List<CapturedFrame> captures;
  final bool busy;

  int get count => captures.length;

  ScanSessionState copyWith({
    CaptureMode? mode,
    List<CapturedFrame>? captures,
    bool? busy,
  }) =>
      ScanSessionState(
        mode: mode ?? this.mode,
        captures: captures ?? this.captures,
        busy: busy ?? this.busy,
      );
}

// -----------------------------------------------------------------------------
// Sesión de la pantalla de cámara
// -----------------------------------------------------------------------------

/// Estado de la cámara: modo, flash y lote de capturas.
///
/// [capture] abre el escáner nativo (o la simulación) y [importFromGallery]
/// la galería; [finish] persiste todo vía [CaptureSaver].
class ScanSessionController extends Notifier<ScanSessionState> {
  @override
  ScanSessionState build() => const ScanSessionState();

  void setMode(CaptureMode mode) => state = state.copyWith(mode: mode);

  void reset() => state = ScanSessionState(mode: state.mode);

  /// Captura con el escáner. Devuelve el fallo, si lo hubo.
  Future<Failure?> capture() => _collect(
        () => ref.read(processingServiceProvider).scan(state.mode.request),
      );

  /// Añade imágenes de la galería al lote. Devuelve el fallo, si lo hubo.
  Future<Failure?> importFromGallery() => _collect(
        () => ref.read(processingServiceProvider).importFromGallery(),
      );

  Future<Failure?> _collect(Future<List<CapturedFrame>> Function() source) async {
    if (state.busy) return null;
    state = state.copyWith(busy: true);
    final result = await guardResult(source);
    // La pantalla pudo cerrarse mientras el escáner nativo estaba abierto.
    if (!ref.mounted) return null;
    switch (result) {
      case Success(:final value):
        state = state.copyWith(captures: [...state.captures, ...value], busy: false);
        return null;
      case Failed(:final failure):
        state = state.copyWith(busy: false);
        return failure;
    }
  }

  /// Guarda las capturas como documento nuevo o, con [targetDocumentId],
  /// como páginas al final de ese documento. Devuelve el id del documento.
  Future<Result<String>> finish({String? targetDocumentId}) async {
    if (state.captures.isEmpty) {
      return const Failed(ValidationFailure('Aún no hay páginas capturadas.'));
    }
    state = state.copyWith(busy: true);
    final result = await ref.read(captureSaverProvider).save(
          state.captures,
          kind: state.mode.kind,
          combineIdCard: state.mode == CaptureMode.idCard,
          targetDocumentId: targetDocumentId,
        );
    if (!ref.mounted) return result;
    state = result.isSuccess
        ? ScanSessionState(mode: state.mode)
        : state.copyWith(busy: false);
    return result;
  }
}

final scanSessionProvider =
    NotifierProvider.autoDispose<ScanSessionController, ScanSessionState>(
  ScanSessionController.new,
);

// -----------------------------------------------------------------------------
// Guardado de capturas
// -----------------------------------------------------------------------------

/// Convierte capturas en páginas persistidas: copia cada imagen al
/// almacenamiento de la app (original intacto), aplica el filtro
/// predeterminado de Ajustes y guarda el documento.
class CaptureSaver {
  CaptureSaver(this._ref);

  final Ref _ref;

  Future<Result<String>> save(
    List<CapturedFrame> frames, {
    DocumentKind kind = DocumentKind.document,
    bool combineIdCard = false,
    String? targetDocumentId,
    String? title,
  }) async {
    final processing = _ref.read(processingServiceProvider);
    final storage = _ref.read(fileStorageServiceProvider);
    final filter = _ref.read(settingsProvider).defaultFilter;
    final actions = _ref.read(documentActionsProvider);
    final now = DateTime.now();
    final documentId = targetDocumentId ?? IdGenerator.newId();

    final built = await guardResult(() async {
      var input = frames;
      if (combineIdCard && frames.length >= 2) {
        final sheet = await processing.combineIdCard(frames[0], frames[1]);
        input = [
          CapturedFrame.memory(sheet, fromScanner: frames[0].fromScanner && frames[1].fromScanner),
          ...frames.skip(2),
        ];
      }

      final pages = <ScannedPage>[];
      for (final (i, frame) in input.indexed) {
        final pageId = IdGenerator.newId();
        final original = frame.path != null
            ? await storage.importOriginalImage(
                documentId: documentId,
                pageId: pageId,
                sourcePath: frame.path!,
              )
            : await storage.saveOriginalImage(
                documentId: documentId,
                pageId: pageId,
                bytes: frame.bytes!,
              );
        final page = ScannedPage(
          id: pageId,
          documentId: documentId,
          order: targetDocumentId == null ? i : 1 << 20, // al final
          originalImagePath: original,
          createdAt: now,
        );
        // Las páginas del escáner nativo conservan lo que el usuario confirmó
        // allí; el filtro de Ajustes solo se aplica a fotos importadas o
        // simuladas. Magic Color, Grises o B&N quedan como opción del editor.
        pages.add(
          await processing.processNewPage(page, frame.fromScanner ? ScanFilterType.original : filter),
        );
      }
      return pages;
    });
    if (built case Failed(:final failure)) return Failed(failure);
    final pages = built.valueOrNull!;

    if (targetDocumentId != null) {
      for (final page in pages) {
        final r = await actions.addPage(targetDocumentId, page);
        if (r case Failed(:final failure)) return Failed(failure);
      }
    } else {
      final r = await actions.save(
        DocumentProject(
          id: documentId,
          title: title ?? _ref.read(settingsProvider).newDocumentTitle(now),
          kind: kind,
          pages: pages,
          createdAt: now,
          updatedAt: now,
        ),
      );
      if (r case Failed(:final failure)) return Failed(failure);
    }
    await processing.releaseCaptureCache();
    return Success(documentId);
  }

  /// "Imagen a PDF" / importar: crea un documento nuevo desde la galería.
  /// Devuelve `null` si el usuario cancela la selección.
  Future<Result<String?>> importGalleryAsDocument() async {
    final picked = await guardResult(
      () => _ref.read(processingServiceProvider).importFromGallery(),
    );
    if (picked case Failed(:final failure)) return Failed(failure);
    final frames = picked.valueOrNull!;
    if (frames.isEmpty) return const Success(null);
    return save(frames);
  }
}

final captureSaverProvider = Provider<CaptureSaver>(CaptureSaver.new);
