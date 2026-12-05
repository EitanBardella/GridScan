import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../core/errors/exceptions.dart';
import '../../domain/domain.dart';
import '../datasources/file_storage_service.dart';
import 'image_pipeline.dart';

/// Procesado real de páginas en isolates, siempre a partir de la imagen
/// fuente ([ScannedPage.sourceImagePath]): el original nunca se modifica y el
/// usuario puede cambiar de filtro o rotación cuantas veces quiera.
///
/// Cada operación escribe un `processed` y una miniatura **con versión nueva**
/// y devuelve la página actualizada; al persistirla con
/// `DocumentRepository.updatePage`, el repositorio borra los archivos previos.
class ImageFilterService {
  ImageFilterService({
    required FileStorageService storage,
    DateTime Function()? clock,
    this.maxDimension = ImagePipeline.defaultMaxDimension,
  })  : _storage = storage,
        _clock = clock ?? DateTime.now;

  final FileStorageService _storage;
  final DateTime Function() _clock;
  final int maxDimension;
  int _sequence = 0;

  /// Sufijo único y monotónico para los archivos de cada versión.
  String _newVersion() =>
      '${_clock().microsecondsSinceEpoch.toRadixString(36)}${(_sequence++).toRadixString(36)}';

  /// Renderiza la página con [filter] y [quarterTurns] (por defecto, los
  /// actuales de la página) y regenera su miniatura.
  Future<ScannedPage> render(
    ScannedPage page, {
    ScanFilterType? filter,
    int? quarterTurns,
    int? brightness,
    int? contrast,
  }) async {
    final effectiveFilter = filter ?? page.filter;
    final turns = (quarterTurns ?? page.rotationQuarterTurns) % 4;
    final b = brightness ?? page.brightness, c = contrast ?? page.contrast;

    // "Original" sin rotar ni ajustes: se muestra la fuente tal cual.
    if (effectiveFilter == ScanFilterType.original && turns == 0 && b == 0 && c == 0) {
      final thumbnail = await _storage.generateThumbnail(
        documentId: page.documentId,
        pageId: page.id,
        sourcePath: page.sourceImagePath,
        version: _newVersion(),
      );
      return page.copyWith(
        filter: effectiveFilter,
        rotationQuarterTurns: 0,
        brightness: 0,
        contrast: 0,
        clearProcessedImage: true,
        thumbnailPath: thumbnail,
      );
    }

    final source = await _read(page.sourceImagePath);
    final maxDim = maxDimension;

    final RenderedImage out;
    try {
      out = await Isolate.run(
        () => ImagePipeline.render(source,
            filter: effectiveFilter, quarterTurns: turns, maxDimension: maxDim, brightness: b, contrast: c),
      );
    } on FormatException catch (e) {
      throw FileStorageException('No se pudo procesar la imagen de la página', e);
    }

    final version = _newVersion();
    final processed = await _storage.saveProcessedImage(
      documentId: page.documentId,
      pageId: page.id,
      bytes: out.bytes,
      version: version,
    );
    final thumbnail = await _storage.generateThumbnail(
      documentId: page.documentId,
      pageId: page.id,
      sourcePath: processed,
      version: version,
    );
    return page.copyWith(
      filter: effectiveFilter,
      rotationQuarterTurns: turns,
      brightness: b,
      contrast: c,
      processedImagePath: processed,
      thumbnailPath: thumbnail,
      widthPx: out.width,
      heightPx: out.height,
    );
  }

  /// Brillo y contraste manuales (−100…100) sobre el filtro actual.
  Future<ScannedPage> adjust(ScannedPage page, {required int brightness, required int contrast}) =>
      render(page, brightness: brightness.clamp(-100, 100), contrast: contrast.clamp(-100, 100));

  /// Censura destructiva de [areas] (fracciones de la imagen tal como se
  /// ve). Las zonas se queman en negro sobre una fuente nueva que sustituye
  /// al original y al recorte: los archivos anteriores los borra el
  /// repositorio al persistir, así que el dato no se puede recuperar.
  /// También se borra el texto OCR de la página.
  Future<ScannedPage> redact(ScannedPage page, List<NormalizedRect> areas) async {
    final source = await _read(page.sourceImagePath);
    final filter = page.filter, turns = page.rotationQuarterTurns, maxDim = maxDimension;
    final b = page.brightness, c = page.contrast;

    final ({Uint8List source, RenderedImage? processed}) out;
    try {
      out = await Isolate.run(
        () => ImagePipeline.redactPage(source,
            areas: areas, filter: filter, quarterTurns: turns, brightness: b, contrast: c, maxDimension: maxDim),
      );
    } on FormatException catch (e) {
      throw FileStorageException('No se pudo censurar la página', e);
    }

    final version = _newVersion();
    final original = await _storage.saveOriginalImage(
      documentId: page.documentId,
      pageId: page.id,
      bytes: out.source,
      version: version,
    );
    final processed = out.processed;
    final processedPath = processed == null
        ? null
        : await _storage.saveProcessedImage(
            documentId: page.documentId,
            pageId: page.id,
            bytes: processed.bytes,
            version: version,
          );
    final thumbnail = await _storage.generateThumbnail(
      documentId: page.documentId,
      pageId: page.id,
      sourcePath: processedPath ?? original,
      version: version,
    );
    return page.copyWith(
      originalImagePath: original,
      clearCroppedImage: true,
      clearCropCorners: true,
      rotationQuarterTurns: 0,
      processedImagePath: processedPath,
      clearProcessedImage: processedPath == null,
      thumbnailPath: thumbnail,
      clearOcrText: true,
      widthPx: processed?.width,
      heightPx: processed?.height,
    );
  }

  /// Gira la página 90° en sentido horario ([quarterTurns] veces).
  Future<ScannedPage> rotate(ScannedPage page, {int quarterTurns = 1}) =>
      render(page, quarterTurns: page.rotationQuarterTurns + quarterTurns);

  /// Prepara una copia temporal de la fuente ya rotada para el recortador,
  /// de modo que el usuario recorta lo que ve.
  Future<String> prepareCropSource(ScannedPage page) async {
    if (page.rotationQuarterTurns % 4 == 0) return page.sourceImagePath;
    final source = await _read(page.sourceImagePath);
    final turns = page.rotationQuarterTurns;
    final rotated = await Isolate.run(() => ImagePipeline.rotateJpeg(source, turns));
    return _storage.writeTempImage('${page.id}_crop_source.jpg', rotated);
  }

  /// Adopta [croppedPath] (salida del recortador) como nueva fuente de la
  /// página y vuelve a aplicar su filtro. La rotación ya va incluida en el
  /// recorte, por lo que se reinicia a 0.
  Future<ScannedPage> applyManualCrop(ScannedPage page, String croppedPath) async {
    final bytes = await _read(croppedPath);
    final stored = await _storage.saveCroppedImage(
      documentId: page.documentId,
      pageId: page.id,
      bytes: bytes,
      version: _newVersion(),
    );
    return render(
      page.copyWith(croppedImagePath: stored, rotationQuarterTurns: 0),
      quarterTurns: 0,
    );
  }

  /// Descarta el recorte manual y vuelve a partir del original.
  Future<ScannedPage> resetCrop(ScannedPage page) => render(
        page.copyWith(clearCroppedImage: true, rotationQuarterTurns: 0),
        quarterTurns: 0,
      );

  /// Estampa [signaturePng] en la página en la posición normalizada indicada
  /// (relativa a la imagen tal como se ve, ya rotada). La fuente firmada pasa
  /// a ser el recorte de la página, así que la firma se conserva aunque se
  /// cambie de filtro; "Restablecer recorte" la descarta.
  Future<ScannedPage> stampSignature(
    ScannedPage page,
    Uint8List signaturePng, {
    required double left,
    required double top,
    required double width,
  }) async {
    final source = await _read(page.sourceImagePath);
    final filter = page.filter, turns = page.rotationQuarterTurns, maxDim = maxDimension;
    final b = page.brightness, c = page.contrast;

    final ({Uint8List source, RenderedImage? processed}) out;
    try {
      out = await Isolate.run(
        () => ImagePipeline.signPage(
          source,
          signaturePng,
          filter: filter,
          quarterTurns: turns,
          left: left,
          top: top,
          width: width,
          maxDimension: maxDim,
          brightness: b,
          contrast: c,
        ),
      );
    } on FormatException catch (e) {
      throw FileStorageException('No se pudo estampar la firma', e);
    }

    final version = _newVersion();
    final signedSource = await _storage.saveCroppedImage(
      documentId: page.documentId,
      pageId: page.id,
      bytes: out.source,
      version: version,
    );
    final processed = out.processed;
    final processedPath = processed == null
        ? null
        : await _storage.saveProcessedImage(
            documentId: page.documentId,
            pageId: page.id,
            bytes: processed.bytes,
            version: version,
          );
    final thumbnail = await _storage.generateThumbnail(
      documentId: page.documentId,
      pageId: page.id,
      sourcePath: processedPath ?? signedSource,
      version: version,
    );
    return page.copyWith(
      croppedImagePath: signedSource,
      rotationQuarterTurns: 0,
      processedImagePath: processedPath,
      clearProcessedImage: processedPath == null,
      thumbnailPath: thumbnail,
      widthPx: processed?.width,
      heightPx: processed?.height,
    );
  }

  /// Une anverso y reverso de un DNI/tarjeta en una hoja A4.
  Future<Uint8List> composeIdCard(Uint8List front, Uint8List back) =>
      Isolate.run(() => ImagePipeline.composeIdCard(front, back));

  Future<Uint8List> _read(String path) async {
    try {
      return await File(path).readAsBytes();
    } on FileSystemException catch (e) {
      throw FileStorageException('No se encontró la imagen de la página', e);
    }
  }
}
