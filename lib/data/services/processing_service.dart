import 'dart:typed_data';

import '../../domain/domain.dart';
import '../datasources/file_storage_service.dart';
import 'image_filter_service.dart';
import 'image_pipeline.dart' show NormalizedRect;
import 'ocr_engine_service.dart';
import 'pdf_engine_service.dart';
import 'placeholder_page_renderer.dart';
import 'scanner_engine_service.dart';

export 'pdf_engine_service.dart';
export 'image_pipeline.dart' show NormalizedRect;
export 'scanner_engine_service.dart' show CapturedFrame, ScanRequest;

/// PDF exportado de un documento y guardado en su carpeta.
class PdfExport {
  const PdfExport({required this.path, required this.bytes, required this.fileName, required this.isProtected});

  final String path;
  final Uint8List bytes;

  /// Nombre sugerido al compartir o guardar ("Contrato.pdf").
  final String fileName;
  final bool isProtected;

  int get sizeBytes => bytes.length;
}

/// Nombre de archivo seguro a partir de un título.
String safeFileName(String title, {String extension = 'pdf'}) {
  var base = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (base.isEmpty) base = 'documento';
  if (base.length > 80) base = base.substring(0, 80).trim();
  return '$base.$extension';
}

/// Punto único de entrada de la UI para las operaciones pesadas.
///
/// **Reales:** escaneo nativo (ML Kit / VisionKit), importación desde galería,
/// filtros, rotación, recorte manual y composición de DNI, delegados en
/// [ScannerEngineService] e [ImageFilterService].
///
/// **Reales también:** OCR offline ([OcrEngineService]), firma manuscrita
/// estampada en la página ([ImageFilterService.stampSignature]) y motor PDF
/// ([PdfEngineService]: exportación y toolkit unir/dividir/comprimir/proteger).
class ProcessingService {
  ProcessingService({
    required ScannerEngineService scanner,
    required ImageFilterService filters,
    required FileStorageService storage,
    OcrEngineService? ocr,
    PdfEngineService? pdf,
  })  : _scanner = scanner,
        _filters = filters,
        _storage = storage,
        _ocr = ocr ?? OcrEngineService(),
        pdf = pdf ?? PdfEngineService();

  final ScannerEngineService _scanner;
  final ImageFilterService _filters;
  final FileStorageService _storage;
  final OcrEngineService _ocr;

  /// Toolkit PDF (pantalla Herramientas).
  final PdfEngineService pdf;

  /// `true` si el OCR nativo está disponible (Android/iOS).
  bool get hasOcr => _ocr.isAvailable;

  bool get hasNativeScanner => _scanner.hasNativeScanner;
  bool get canCropManually => _scanner.canCropManually;

  // ---------------------------------------------------------------------------
  // Captura
  // ---------------------------------------------------------------------------

  Future<List<CapturedFrame>> scan(ScanRequest request) => _scanner.scan(request);

  Future<List<CapturedFrame>> importFromGallery({int? limit}) =>
      _scanner.importFromGallery(limit: limit);

  /// Une anverso y reverso en una sola página A4 a tamaño real.
  Future<Uint8List> combineIdCard(CapturedFrame front, CapturedFrame back) async =>
      _filters.composeIdCard(await front.read(), await back.read());

  Future<void> releaseCaptureCache() => _scanner.cleanTemporaryFiles();

  /// Página sintética (datos de ejemplo y entornos sin cámara).
  Future<Uint8List> captureFrame({required int seed, bool isIdCard = false}) async =>
      PlaceholderPageRenderer.render(seed: seed, isIdCard: isIdCard);

  // ---------------------------------------------------------------------------
  // Edición de página (no destructiva)
  // ---------------------------------------------------------------------------

  /// Procesa una página recién capturada con el filtro predeterminado.
  Future<ScannedPage> processNewPage(ScannedPage page, ScanFilterType filter) =>
      _filters.render(page, filter: filter, quarterTurns: 0);

  /// Renderiza [page] con [filter] a partir de su imagen fuente.
  Future<ScannedPage> applyFilter(ScannedPage page, ScanFilterType filter) =>
      _filters.render(page, filter: filter);

  /// Gira 90° a la derecha.
  Future<ScannedPage> rotate(ScannedPage page) => _filters.rotate(page);

  /// Abre el recortador nativo. `null` si el usuario cancela.
  Future<ScannedPage?> cropManually(ScannedPage page) async {
    final source = await _filters.prepareCropSource(page);
    final cropped = await _scanner.cropManually(source);
    if (cropped == null) return null;
    return _filters.applyManualCrop(page, cropped);
  }

  /// Brillo y contraste manuales (−100…100), aplicados tras el filtro.
  Future<ScannedPage> adjustImage(ScannedPage page, {required int brightness, required int contrast}) =>
      _filters.adjust(page, brightness: brightness, contrast: contrast);

  /// Censura destructiva: quema [areas] en negro y borra el OCR.
  Future<ScannedPage> redact(ScannedPage page, List<NormalizedRect> areas) => _filters.redact(page, areas);

  /// Descarta el recorte manual y vuelve a la imagen original.
  Future<ScannedPage> resetCrop(ScannedPage page) => _filters.resetCrop(page);

  // ---------------------------------------------------------------------------
  // OCR
  // ---------------------------------------------------------------------------

  /// Reconoce el texto de [page] (resultado en `ocrText`, listo para
  /// persistir con `updatePage` y aparecer en la búsqueda).
  Future<ScannedPage> recognizeText(ScannedPage page) => _ocr.recognizePage(page);

  // ---------------------------------------------------------------------------
  // Firma
  // ---------------------------------------------------------------------------

  /// Estampa la firma en [page] en la posición [placement].
  Future<ScannedPage> signPage(ScannedPage page, Uint8List signaturePng, StampPlacement placement) =>
      _filters.stampSignature(
        page,
        signaturePng,
        left: placement.left,
        top: placement.top,
        width: placement.width,
      );

  // ---------------------------------------------------------------------------
  // PDF
  // ---------------------------------------------------------------------------

  /// Genera el PDF de [document], lo guarda en su carpeta (sustituyendo el
  /// anterior) y lo devuelve. El llamador persiste `pdfPath`.
  Future<PdfExport> exportPdf(DocumentProject document, PdfExportOptions options) async {
    final bytes = await pdf.buildDocumentPdf(document, options);
    final path = await _storage.savePdf(
      documentId: document.id,
      bytes: bytes,
      version: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
    );
    final previous = document.pdfPath;
    if (previous != null && previous != path) await _storage.deleteFile(previous);
    return PdfExport(
      path: path,
      bytes: bytes,
      fileName: safeFileName(document.title),
      isProtected: options.isProtected,
    );
  }

  /// Escribe [bytes] en un temporal con nombre legible (para compartir).
  Future<String> writeShareFile(String fileName, List<int> bytes) => _storage.writeTempFile(fileName, bytes);
}
