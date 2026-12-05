import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfium_dart/pdfium_dart.dart' as pdfium;
import 'package:pdfrx/pdfrx.dart' as rx;

import '../../core/errors/exceptions.dart';
import 'pdf_toolkit.dart' show StampPlacement;

/// Lectura y manipulación de PDFs existentes con PDFium (vía `pdfrx`,
/// licencia BSD/MIT): abrir (con contraseña), contar páginas, extraer texto,
/// unir, dividir, descifrar, rasterizar y estampar imágenes.
///
/// PDFium trabaja en su propio isolate de fondo, así que estas llamadas se
/// hacen desde el isolate principal (no dentro de `Isolate.run`).
abstract final class PdfiumToolkit {
  static int _sourceSeq = 0;
  static Future<void>? _init;

  /// Inicializa PDFium una sola vez. En la app `main` ya llama a
  /// `pdfrxFlutterInitialize()`; aquí se cubre el caso de tests y de
  /// llamadas tempranas.
  static Future<void> ensureInitialized() =>
      _init ??= rx.pdfrxInitialize(tmpPath: p.join(Directory.systemTemp.path, 'pdfrx'));

  static String _sourceName() => 'gridscan-mem-${_sourceSeq++}';

  /// Abre [bytes]; traduce los errores de PDFium a excepciones de dominio.
  static Future<rx.PdfDocument> open(Uint8List bytes, {String? password}) async {
    await ensureInitialized();
    final hasPassword = password != null && password.isNotEmpty;
    try {
      return await rx.PdfDocument.openData(
        bytes,
        passwordProvider: hasPassword ? rx.createSimplePasswordProvider(password) : null,
        firstAttemptByEmptyPassword: !hasPassword,
        sourceName: _sourceName(),
        // Todo en memoria nativa: sin lecturas bajo demanda, cuyo callback
        // vive en el isolate de PDFium y no puede invocarse desde
        // `useNativeDocumentHandle` (estampar firmas).
        maxSizeToCacheOnMemory: bytes.length + 1,
      );
    } on rx.PdfPasswordException catch (e) {
      throw PdfPasswordException(
        hasPassword ? 'La contraseña del PDF no es correcta' : 'El PDF está protegido con contraseña',
        e,
      );
    } catch (e) {
      throw PdfProcessingException('El archivo no es un PDF válido', e);
    }
  }

  /// Abre [bytes], ejecuta [action] y libera el documento.
  static Future<T> use<T>(Uint8List bytes, Future<T> Function(rx.PdfDocument doc) action, {String? password}) async {
    final doc = await open(bytes, password: password);
    try {
      return await action(doc);
    } finally {
      await doc.dispose();
    }
  }

  static Future<int> pageCount(Uint8List bytes, {String? password}) =>
      use(bytes, (doc) async => doc.pages.length, password: password);

  /// Tamaño en puntos de cada página.
  static Future<List<({double width, double height})>> pageSizes(Uint8List bytes, {String? password}) => use(
        bytes,
        (doc) async => [for (final page in doc.pages) (width: page.width, height: page.height)],
        password: password,
      );

  static Future<bool> isEncrypted(Uint8List bytes) async {
    try {
      await use(bytes, (_) async {});
      return false;
    } on PdfPasswordException {
      return true;
    }
  }

  /// Texto nativo (vectorial) de cada página; cadena vacía si la página es
  /// una imagen escaneada.
  static Future<List<String>> pageTexts(Uint8List bytes, {String? password, List<int>? pages}) => use(
        bytes,
        (doc) async => [
          for (final i in pages ?? [for (var i = 0; i < doc.pages.length; i++) i])
            if (i >= 0 && i < doc.pages.length) (await doc.pages[i].loadText())?.fullText ?? '',
        ],
        password: password,
      );

  /// Une varios PDFs en el orden dado. [passwords] se alinea con [pdfs].
  static Future<Uint8List> merge(List<Uint8List> pdfs, {List<String?>? passwords}) async {
    if (pdfs.length < 2) {
      throw const ValidationException('Selecciona al menos 2 PDFs para unir');
    }
    final sources = <rx.PdfDocument>[];
    try {
      for (final (i, bytes) in pdfs.indexed) {
        sources.add(await open(bytes, password: passwords?.elementAtOrNull(i)));
      }
      return await _assemble([for (final s in sources) ...s.pages]);
    } finally {
      for (final s in sources) {
        await s.dispose();
      }
    }
  }

  /// Nuevo PDF con las páginas [pageIndexes] (base 0) en ese orden. Sirve
  /// para dividir/extraer, reordenar y descifrar.
  static Future<Uint8List> extractPages(Uint8List bytes, List<int> pageIndexes, {String? password}) {
    if (pageIndexes.isEmpty) {
      throw const ValidationException('No se seleccionó ninguna página');
    }
    return use(bytes, (doc) async {
      final count = doc.pages.length;
      for (final i in pageIndexes) {
        if (i < 0 || i >= count) {
          throw ValidationException('La página ${i + 1} no existe (el PDF tiene $count)');
        }
      }
      return _assemble([for (final i in pageIndexes) doc.pages[i]]);
    }, password: password);
  }

  /// Copia sin cifrar de todas las páginas.
  static Future<Uint8List> decrypt(Uint8List bytes, {required String password}) =>
      use(bytes, (doc) => _assemble(doc.pages), password: password);

  /// Reescritura completa (sin actualizaciones incrementales acumuladas).
  static Future<Uint8List> optimize(Uint8List bytes, {String? password}) =>
      use(bytes, (doc) => doc.encodePdf(), password: password);

  /// Documento nuevo con [pages] (de documentos aún abiertos).
  static Future<Uint8List> _assemble(List<rx.PdfPage> pages) async {
    final target = await rx.PdfDocument.createNew(sourceName: _sourceName());
    try {
      target.pages = pages;
      return await target.encodePdf();
    } finally {
      await target.dispose();
    }
  }

  /// Renderiza la página [index] a [dpi] como imagen RGBA (fondo blanco).
  static Future<img.Image> renderPage(rx.PdfDocument doc, int index, {double dpi = 110}) async {
    if (index < 0 || index >= doc.pages.length) {
      throw PdfProcessingException('La página ${index + 1} no existe');
    }
    final page = doc.pages[index];
    final scale = dpi / 72;
    final rendered = await page.render(
      fullWidth: page.width * scale,
      fullHeight: page.height * scale,
      backgroundColor: 0xffffffff,
    );
    if (rendered == null) throw PdfProcessingException('No se pudo mostrar la página ${index + 1}');
    try {
      return img.Image.fromBytes(
        width: rendered.width,
        height: rendered.height,
        bytes: Uint8List.fromList(rendered.pixels).buffer,
        numChannels: 4,
        order: img.ChannelOrder.bgra,
      );
    } finally {
      rendered.dispose();
    }
  }

  /// Estampa [png] (con transparencia) en la página [pageIndex] como objeto
  /// de imagen nativo: el resto de la página sigue siendo vectorial.
  static Future<Uint8List> stampImage(
    Uint8List bytes,
    Uint8List png, {
    required int pageIndex,
    required StampPlacement placement,
    String? password,
  }) async {
    final decoded = img.decodeImage(png);
    if (decoded == null) throw const PdfProcessingException('La firma no es una imagen válida');
    final stamp = decoded.convert(numChannels: 4);
    return use(bytes, (doc) async {
      if (pageIndex < 0 || pageIndex >= doc.pages.length) {
        throw ValidationException('La página ${pageIndex + 1} no existe');
      }
      final page = doc.pages[pageIndex];
      final w = page.width * placement.width;
      final h = w * stamp.height / stamp.width;
      final left = page.width * placement.left;
      // PDF mide desde abajo: la esquina superior queda a `top` del borde.
      final bottom = page.height * (1 - placement.top) - h;
      final ok = await doc.useNativeDocumentHandle((handle) {
        final lib = pdfium.getPdfium(modulePath: rx.Pdfrx.pdfiumModulePath);
        final pdfium.FPDF_DOCUMENT document = ffi.Pointer.fromAddress(handle);
        final nativePage = lib.FPDF_LoadPage(document, pageIndex);
        if (nativePage == ffi.nullptr) return false;
        final bitmap = lib.FPDFBitmap_Create(stamp.width, stamp.height, 1);
        try {
          final stride = lib.FPDFBitmap_GetStride(bitmap);
          final buffer = lib.FPDFBitmap_GetBuffer(bitmap).cast<ffi.Uint8>().asTypedList(stride * stamp.height);
          for (final px in stamp) {
            final o = px.y * stride + px.x * 4;
            buffer[o] = px.b.toInt();
            buffer[o + 1] = px.g.toInt();
            buffer[o + 2] = px.r.toInt();
            buffer[o + 3] = px.a.toInt();
          }
          final object = lib.FPDFPageObj_NewImageObj(document);
          if (lib.FPDFImageObj_SetBitmap(ffi.nullptr, 0, object, bitmap) == 0) {
            lib.FPDFPageObj_Destroy(object);
            return false;
          }
          lib.FPDFImageObj_SetMatrix(object, w, 0, 0, h, left, bottom);
          lib.FPDFPage_InsertObject(nativePage, object);
          return lib.FPDFPage_GenerateContent(nativePage) != 0;
        } finally {
          lib.FPDFBitmap_Destroy(bitmap);
          lib.FPDF_ClosePage(nativePage);
        }
      });
      if (!ok) throw const PdfProcessingException('No se pudo estampar la firma');
      await doc.reloadPages(pageNumbersToReload: [pageIndex + 1]);
      return doc.encodePdf(removeSecurity: true);
    }, password: password);
  }
}
