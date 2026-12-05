import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../core/errors/exceptions.dart';
import '../../domain/domain.dart';
import 'pdf_toolkit.dart';
import 'pdfium_toolkit.dart';

export 'pdf_toolkit.dart'
    show JpegStep, PdfExportOptions, PdfPageSize, PdfPermissionSet, PdfQuality, StampPlacement;

/// Rasteriza las páginas de un PDF a PNG (para recomprimirlo).
abstract interface class PdfRasterizer {
  /// PNG de cada página (o solo de [pages], índices base 0).
  Stream<Uint8List> rasterize(Uint8List pdf, {required double dpi, List<int>? pages});
}

/// PDFium vía `pdfrx` (todas las plataformas nativas).
class PdfiumRasterizer implements PdfRasterizer {
  const PdfiumRasterizer();

  @override
  Stream<Uint8List> rasterize(Uint8List pdf, {required double dpi, List<int>? pages}) async* {
    final doc = await PdfiumToolkit.open(pdf);
    try {
      for (final i in pages ?? [for (var i = 0; i < doc.pages.length; i++) i]) {
        if (i < 0 || i >= doc.pages.length) return;
        final image = await PdfiumToolkit.renderPage(doc, i, dpi: dpi);
        yield await Isolate.run(() => img.encodePng(image, level: 1));
      }
    } finally {
      await doc.dispose();
    }
  }
}

/// Resultado de comprimir un PDF.
class PdfCompressionResult {
  const PdfCompressionResult({
    required this.bytes,
    required this.originalSize,
    required this.rasterized,
  });

  final Uint8List bytes;
  final int originalSize;

  /// `true` si las páginas se convirtieron en imágenes recomprimidas.
  final bool rasterized;

  int get compressedSize => bytes.length;
  int get savedBytes => originalSize - compressedSize;
  double get savedRatio => originalSize == 0 ? 0 : savedBytes / originalSize;
  bool get improved => savedBytes > 0;
}

/// Motor PDF: genera PDFs a partir de las páginas escaneadas y ofrece el
/// toolkit heredado de HexGrid (unir, dividir, reordenar, comprimir,
/// proteger y firmar PDFs existentes). Todo el trabajo pesado corre en
/// isolates.
class PdfEngineService {
  PdfEngineService({PdfRasterizer? rasterizer}) : _rasterizer = rasterizer;

  /// Con el rasterizador de PDFium; sin él (constructor por defecto) la
  /// compresión usa solo la reescritura sin pérdidas.
  factory PdfEngineService.platformDefault() =>
      PdfEngineService(rasterizer: kIsWeb ? null : const PdfiumRasterizer());

  final PdfRasterizer? _rasterizer;

  bool get canRasterize => _rasterizer != null;

  // ---------------------------------------------------------------------------
  // Exportar documentos escaneados
  // ---------------------------------------------------------------------------

  /// PDF con las páginas de [document] (imagen mostrada de cada una).
  Future<Uint8List> buildDocumentPdf(DocumentProject document, PdfExportOptions options) async {
    final images = <Uint8List>[];
    for (final page in document.pages) {
      try {
        images.add(await File(page.displayImagePath).readAsBytes());
      } on FileSystemException catch (e) {
        throw FileStorageException('No se encontró la imagen de la página ${page.order + 1}', e);
      }
    }
    // Páginas con OCR → capa de texto invisible (PDF buscable).
    final texts = [for (final page in document.pages) page.hasOcr ? page.ocrText : null];
    return imagesToPdf(images, options, title: document.title, texts: texts);
  }

  Future<Uint8List> imagesToPdf(
    List<Uint8List> images,
    PdfExportOptions options, {
    String? title,
    List<String?>? texts,
  }) async {
    final pageSize = options.pageSize, quality = options.quality, password = options.password;
    Future<Uint8List> build(JpegStep? step) => _run(() async {
          return PdfToolkit.imagesToPdf(images,
              pageSize: pageSize, quality: quality, title: title, texts: texts, step: step, password: password);
        });

    final target = options.targetSizeBytes;
    if (target == null) return build(null);
    // Peso objetivo: busca el escalón más nítido que quepa en [target].
    final attempts = <int, Uint8List>{};
    Future<Uint8List> attempt(int i) async => attempts[i] ??= await build(PdfToolkit.targetSteps[i]);
    final best = await PdfToolkit.firstStepUnder(
      PdfToolkit.targetSteps.length,
      target,
      (i) async => (await attempt(i)).length,
    );
    return attempt(best);
  }

  // ---------------------------------------------------------------------------
  // Toolkit
  // ---------------------------------------------------------------------------

  Future<int> pageCount(Uint8List pdf, {String? password}) =>
      _guard(() => PdfiumToolkit.pageCount(pdf, password: password));

  Future<bool> isEncrypted(Uint8List pdf) => _guard(() => PdfiumToolkit.isEncrypted(pdf));

  Future<Uint8List> merge(List<Uint8List> pdfs, {List<String?>? passwords}) =>
      _guard(() => PdfiumToolkit.merge(pdfs, passwords: passwords));

  /// Extrae (o reordena) páginas; [pageIndexes] en base 0.
  Future<Uint8List> extractPages(Uint8List pdf, List<int> pageIndexes, {String? password}) =>
      _guard(() => PdfiumToolkit.extractPages(pdf, pageIndexes, password: password));

  /// Texto nativo de cada página (o de [pages], base 0). Vacío en páginas
  /// escaneadas sin capa de texto.
  Future<List<String>> pageTexts(Uint8List pdf, {String? password, List<int>? pages}) =>
      _guard(() => PdfiumToolkit.pageTexts(pdf, password: password, pages: pages));

  /// Protege [pdf] con contraseña (AES-256).
  ///
  /// PDFium no sabe cifrar, así que cada página se renderiza a 150 ppp y el
  /// PDF se reconstruye con `package:pdf` + cifrado propio; el texto nativo
  /// se conserva como capa invisible, así que sigue siendo buscable.
  Future<Uint8List> protect(
    Uint8List pdf, {
    required String password,
    bool allowPrint = true,
    bool allowCopy = false,
    String? currentPassword,
    double dpi = 150,
  }) async {
    if (password.isEmpty) {
      throw const ValidationException('La contraseña no puede estar vacía');
    }
    final pages = await _guard(() => PdfiumToolkit.use(pdf, (doc) async {
          final out = <({Uint8List jpeg, String text, double width, double height})>[];
          for (var i = 0; i < doc.pages.length; i++) {
            final page = doc.pages[i];
            final image = await PdfiumToolkit.renderPage(doc, i, dpi: dpi);
            final jpeg = await Isolate.run(() => Uint8List.fromList(img.encodeJpg(image, quality: 85)));
            final text = (await page.loadText())?.fullText ?? '';
            out.add((jpeg: jpeg, text: text, width: page.width, height: page.height));
          }
          return out;
        }, password: currentPassword));
    final permissions = PdfPermissionSet(print: allowPrint, copy: allowCopy);
    return _run(() => PdfToolkit.jpegsToPdf(
          [for (final p in pages) p.jpeg],
          [for (final p in pages) (width: p.width, height: p.height)],
          texts: [for (final p in pages) p.text],
          password: password,
          permissions: permissions,
        ));
  }

  Future<Uint8List> stampImage(
    Uint8List pdf,
    Uint8List png, {
    required int pageIndex,
    StampPlacement placement = StampPlacement.bottomRight,
    String? password,
  }) =>
      _guard(() => PdfiumToolkit.stampImage(pdf, png, pageIndex: pageIndex, placement: placement, password: password));

  /// Comprime [pdf]. Con [PdfQuality.high] solo reescribe sin pérdidas; con
  /// media/baja, si hay rasterizador, también prueba a convertir cada página
  /// en un JPEG recomprimido. Devuelve la variante más pequeña (o el original
  /// si ninguna lo mejora).
  Future<PdfCompressionResult> compress(Uint8List pdf, {PdfQuality level = PdfQuality.medium, String? password}) async {
    var best = pdf;
    var rasterized = false;

    final lossless = await _guard(() => PdfiumToolkit.optimize(pdf, password: password));
    // Si estaba cifrado, la reescritura lo descifra: no se usa como resultado.
    final encrypted = password != null && password.isNotEmpty;
    if (!encrypted && lossless.length < best.length) best = lossless;

    final rasterizer = _rasterizer;
    if (rasterizer != null && level != PdfQuality.high && !encrypted) {
      try {
        final sizes = await pageSizes(pdf);
        final quality = level.jpegQuality;
        final jpegs = <Uint8List>[];
        await for (final png in rasterizer.rasterize(pdf, dpi: level.rasterDpi)) {
          jpegs.add(await Isolate.run(() => PdfToolkit.rasterToJpeg(png, quality)));
        }
        final raster = await _run(() => PdfToolkit.jpegsToPdf(jpegs, sizes));
        if (raster.length < best.length) {
          best = raster;
          rasterized = true;
        }
      } catch (e) {
        debugPrint('[pdf] compresión por rasterizado no disponible: $e');
      }
    }
    return PdfCompressionResult(bytes: best, originalSize: pdf.length, rasterized: rasterized);
  }

  /// Comprime [pdf] para que pese como mucho [targetBytes]: rasteriza las
  /// páginas una vez y baja calidad JPEG y resolución por escalones (búsqueda
  /// binaria) hasta cumplir. Si ni el escalón más liviano lo consigue,
  /// devuelve ese (el llamador compara con [targetBytes]).
  Future<PdfCompressionResult> compressToTarget(Uint8List pdf, {required int targetBytes, String? password}) async {
    if (pdf.length <= targetBytes) {
      return PdfCompressionResult(bytes: pdf, originalSize: pdf.length, rasterized: false);
    }
    final lossless = await _guard(() => PdfiumToolkit.optimize(pdf, password: password));
    final encrypted = password != null && password.isNotEmpty;
    if (!encrypted && lossless.length <= targetBytes) {
      return PdfCompressionResult(bytes: lossless, originalSize: pdf.length, rasterized: false);
    }
    final rasterizer = _rasterizer;
    if (rasterizer == null) {
      throw const PdfProcessingException('Comprimir a un peso concreto solo está disponible en Android e iOS.');
    }
    if (encrypted) {
      throw const PdfPasswordException('Quita la contraseña del PDF antes de comprimirlo a un peso concreto');
    }
    final sizes = await pageSizes(pdf);
    final pngs = <Uint8List>[];
    try {
      await for (final png in rasterizer.rasterize(pdf, dpi: 150)) {
        pngs.add(png);
      }
    } catch (e) {
      throw PdfProcessingException('No se pudieron renderizar las páginas', e);
    }
    const steps = PdfToolkit.rasterTargetSteps;
    final attempts = <int, Uint8List>{};
    Future<Uint8List> attempt(int i) async => attempts[i] ??= await _run(() async {
          final step = steps[i];
          final jpegs = [for (final png in pngs) PdfToolkit.rasterToJpeg(png, step.quality, scale: step.scale)];
          return PdfToolkit.jpegsToPdf(jpegs, sizes);
        });
    final best = await PdfToolkit.firstStepUnder(steps.length, targetBytes, (i) async => (await attempt(i)).length);
    final bytes = await attempt(best);
    final smaller = bytes.length < lossless.length ? bytes : lossless;
    return PdfCompressionResult(bytes: smaller, originalSize: pdf.length, rasterized: identical(smaller, bytes));
  }

  /// "PDF a JPG": una imagen JPEG por página.
  Future<List<Uint8List>> toJpegs(Uint8List pdf, {double dpi = 150, int quality = 88}) async {
    final rasterizer = _rasterizer;
    if (rasterizer == null) {
      throw const PdfProcessingException('Convertir PDF a imagen solo está disponible en Android e iOS.');
    }
    if (await isEncrypted(pdf)) {
      throw const PdfPasswordException('Quita la contraseña del PDF antes de convertirlo a imagen');
    }
    final out = <Uint8List>[];
    try {
      await for (final png in rasterizer.rasterize(pdf, dpi: dpi)) {
        out.add(await Isolate.run(() => PdfToolkit.rasterToJpeg(png, quality)));
      }
    } on AppException {
      rethrow;
    } catch (e) {
      throw PdfProcessingException('No se pudieron renderizar las páginas', e);
    }
    return out;
  }

  /// PNG de la página [index] (base 0) para el lector PDF. [pdf] no debe
  /// estar cifrado (ver [decrypt]).
  Future<Uint8List> renderPage(Uint8List pdf, int index, {double dpi = 110}) async {
    final rasterizer = _rasterizer;
    if (rasterizer == null) {
      throw const PdfProcessingException('La vista previa de PDF solo está disponible en Android e iOS.');
    }
    try {
      return await rasterizer.rasterize(pdf, dpi: dpi, pages: [index]).first;
    } on StateError catch (e) {
      throw PdfProcessingException('La página ${index + 1} no existe', e);
    } catch (e) {
      throw PdfProcessingException('No se pudo mostrar la página ${index + 1}', e);
    }
  }

  /// Copia sin cifrar de un PDF protegido (para mostrarlo o convertirlo).
  Future<Uint8List> decrypt(Uint8List pdf, {required String password}) =>
      _guard(() => PdfiumToolkit.decrypt(pdf, password: password));

  /// Tamaño en puntos de cada página.
  Future<List<({double width, double height})>> pageSizes(Uint8List pdf, {String? password}) =>
      _guard(() => PdfiumToolkit.pageSizes(pdf, password: password));

  /// Ejecuta [action] (PDFium, en el isolate principal) y traduce los
  /// errores inesperados.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppException {
      rethrow;
    } catch (e) {
      throw PdfProcessingException('No se pudo procesar el PDF', e);
    }
  }

  /// Ejecuta [action] en un isolate y traduce los errores inesperados.
  Future<T> _run<T>(FutureOr<T> Function() action) async {
    try {
      return await Isolate.run(action);
    } on AppException {
      rethrow;
    } catch (e) {
      throw PdfProcessingException('No se pudo procesar el PDF', e);
    }
  }
}
