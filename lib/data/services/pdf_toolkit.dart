import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;

import '../../core/errors/exceptions.dart';
import '../../domain/entities/pdf_page_size.dart';
import 'image_pipeline.dart';
import 'pdf_security.dart';

export '../../domain/entities/pdf_page_size.dart';
export 'pdf_security.dart' show PdfPermissionSet;

/// Calidad / compresión de las imágenes dentro del PDF.
enum PdfQuality {
  high('Alta', 'Máxima nitidez', ImagePipeline.defaultMaxDimension, 90, 150),
  medium('Media', 'Equilibrada', 2200, 72, 110),
  low('Baja', 'Ideal para trámites', 1500, 50, 80);

  const PdfQuality(this.label, this.caption, this.maxDimension, this.jpegQuality, this.rasterDpi);

  final String label;
  final String caption;

  /// Lado mayor de cada página en píxeles.
  final int maxDimension;
  final int jpegQuality;

  /// Resolución al recomprimir un PDF existente rasterizando sus páginas.
  final double rasterDpi;
}

/// Opciones de "Exportar a PDF".
class PdfExportOptions {
  const PdfExportOptions({
    this.pageSize = PdfPageSize.auto,
    this.quality = PdfQuality.high,
    this.password,
    this.targetSizeBytes,
  });

  final PdfPageSize pageSize;
  final PdfQuality quality;

  /// Peso máximo deseado: si se indica, la calidad JPEG y la resolución se
  /// ajustan hasta quedar por debajo (sustituye a [quality]).
  final int? targetSizeBytes;

  /// Contraseña de apertura; `null` o vacía = sin cifrar.
  final String? password;

  bool get isProtected => password != null && password!.isNotEmpty;
}

/// Lado mayor (px) y calidad JPEG de las páginas al apuntar a un peso.
typedef JpegStep = ({int maxDimension, int quality});

/// Posición normalizada (0–1) de una imagen estampada sobre una página:
/// esquina superior izquierda y ancho relativos a la página.
class StampPlacement {
  const StampPlacement({required this.left, required this.top, required this.width})
      : assert(width > 0 && width <= 1);

  final double left;
  final double top;
  final double width;

  /// Esquina inferior derecha con un margen del 6 %.
  static const bottomRight = StampPlacement(left: 0.56, top: 0.80, width: 0.38);
}

/// Operaciones PDF puras y síncronas (o sin dependencias de plataforma),
/// pensadas para ejecutarse dentro de `Isolate.run`.
///
/// La generación (y el cifrado AES-256) usa `package:pdf`; la lectura y
/// manipulación de PDFs existentes vive en `PdfiumToolkit` (PDFium vía
/// `pdfrx`). Todo es software libre.
abstract final class PdfToolkit {
  static const double _a4LongSide = 841.89; // puntos

  // ---------------------------------------------------------------------------
  // Generación
  // ---------------------------------------------------------------------------

  /// Recodifica una imagen de página a JPEG según [quality]. Si ya es un JPEG
  /// dentro del tamaño permitido y la calidad es alta, se usa tal cual.
  static Uint8List encodePageImage(Uint8List source, PdfQuality quality, {JpegStep? step}) {
    final decoder = img.findDecoderForData(source);
    final info = decoder?.startDecode(source);
    if (step == null &&
        quality == PdfQuality.high &&
        decoder is img.JpegDecoder &&
        info != null &&
        math.max(info.width, info.height) <= quality.maxDimension) {
      return source;
    }
    final image = ImagePipeline.limitSize(ImagePipeline.decode(source), step?.maxDimension ?? quality.maxDimension);
    return img.encodeJpg(image, quality: step?.quality ?? quality.jpegQuality);
  }

  /// Escalones de "peso objetivo" para imágenes escaneadas, de mayor a menor
  /// calidad (lado mayor en px, calidad JPEG).
  static const List<JpegStep> targetSteps = [
    (maxDimension: 2480, quality: 82),
    (maxDimension: 2200, quality: 72),
    (maxDimension: 2000, quality: 62),
    (maxDimension: 1800, quality: 54),
    (maxDimension: 1600, quality: 46),
    (maxDimension: 1400, quality: 38),
    (maxDimension: 1240, quality: 32),
    (maxDimension: 1100, quality: 26),
    (maxDimension: 950, quality: 22),
    (maxDimension: 800, quality: 18),
    (maxDimension: 650, quality: 15),
  ];

  /// Escalones para recomprimir PDFs rasterizados (escala sobre el render,
  /// calidad JPEG).
  static const List<({double scale, int quality})> rasterTargetSteps = [
    (scale: 1.0, quality: 85),
    (scale: 1.0, quality: 70),
    (scale: 1.0, quality: 56),
    (scale: 0.85, quality: 48),
    (scale: 0.75, quality: 40),
    (scale: 0.65, quality: 34),
    (scale: 0.55, quality: 28),
    (scale: 0.45, quality: 22),
    (scale: 0.38, quality: 18),
    (scale: 0.3, quality: 15),
  ];

  /// Índice del primer escalón (de [count]) cuyo resultado mide como mucho
  /// [target], buscando en binario: el peso decrece con cada escalón. Si
  /// ninguno lo cumple devuelve el último (el más liviano).
  static Future<int> firstStepUnder(int count, int target, Future<int> Function(int step) sizeOf) async {
    var lo = 0, hi = count - 1, best = count - 1;
    while (lo <= hi) {
      final mid = (lo + hi) ~/ 2;
      if (await sizeOf(mid) <= target) {
        best = mid;
        hi = mid - 1;
      } else {
        lo = mid + 1;
      }
    }
    return best;
  }

  /// Crea un PDF con una imagen por página.
  ///
  /// Si [texts] trae el texto OCR de una página (alineado con [images]), se
  /// añade encima de la imagen como capa invisible: el PDF resultante permite
  /// seleccionar, copiar y buscar (Ctrl+F) en cualquier lector.
  static Future<Uint8List> imagesToPdf(
    List<Uint8List> images, {
    PdfPageSize pageSize = PdfPageSize.auto,
    PdfQuality quality = PdfQuality.high,
    String? title,
    List<String?>? texts,
    JpegStep? step,
    String? password,
    PdfPermissionSet permissions = const PdfPermissionSet(),
  }) async {
    if (images.isEmpty) {
      throw const PdfProcessingException('El documento no tiene páginas');
    }
    final doc = _newDocument(title: title, password: password, permissions: permissions);
    for (final (index, source) in images.indexed) {
      final jpeg = encodePageImage(source, quality, step: step);
      final info = img.findDecoderForData(jpeg)?.startDecode(jpeg);
      if (info == null) throw const PdfProcessingException('Formato de imagen no soportado');
      final image = pw.MemoryImage(jpeg);
      final landscape = info.width > info.height;
      final format = switch (pageSize) {
        PdfPageSize.auto => _autoFormat(info.width, info.height),
        PdfPageSize.a4 => landscape ? pdf.PdfPageFormat.a4.landscape : pdf.PdfPageFormat.a4,
        PdfPageSize.letter => landscape ? pdf.PdfPageFormat.letter.landscape : pdf.PdfPageFormat.letter,
      };
      final margin = pageSize == PdfPageSize.auto ? 0.0 : 18.0;
      // Caja que ocupa la imagen dentro de la hoja (BoxFit.contain).
      final scale = math.min((format.width - 2 * margin) / info.width, (format.height - 2 * margin) / info.height);
      final box = Size(info.width * scale, info.height * scale);
      final text = texts?.elementAtOrNull(index);
      doc.addPage(
        pw.Page(
          pageFormat: format.copyWith(marginTop: 0, marginBottom: 0, marginLeft: 0, marginRight: 0),
          margin: pw.EdgeInsets.all(margin),
          build: (_) => pw.Center(
            child: pw.SizedBox(
              width: box.width,
              height: box.height,
              child: pw.Stack(
                children: [
                  pw.Positioned.fill(child: pw.Image(image, fit: pw.BoxFit.fill)),
                  if (text != null && text.trim().isNotEmpty) pw.Positioned.fill(child: _ocrLayer(text, box)),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return doc.save();
  }

  /// Capa de texto invisible (modo de render 3 de PDF) sobre una página de
  /// tamaño [box]. El OCR guarda solo texto plano, sin coordenadas: las
  /// líneas se reparten de arriba abajo en el orden reconocido, con cada una
  /// encogida para caber en el ancho de la página.
  static pw.Widget _ocrLayer(String text, Size box) {
    final lines = [
      for (final l in text.split('\n'))
        if (pdfSafeText(l).trim() case final t when t.isNotEmpty) t,
    ];
    if (lines.isEmpty) return pw.SizedBox();
    final padX = box.width * 0.06, padY = box.height * 0.05;
    // Como mínimo 30 renglones de alto: unas pocas líneas no se estiran
    // sobre toda la hoja.
    final slot = (box.height - 2 * padY) / math.max(lines.length, 30);
    final fontSize = math.max(1.0, slot * 0.8);
    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: padX, vertical: padY),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            pw.SizedBox(
              width: box.width - 2 * padX,
              height: slot,
              child: pw.FittedBox(
                fit: pw.BoxFit.scaleDown,
                alignment: pw.Alignment.centerLeft,
                child: pw.Text(
                  line,
                  softWrap: false,
                  style: pw.TextStyle(
                    fontSize: fontSize,
                    color: pdf.PdfColors.black,
                    renderingMode: pdf.PdfTextRenderingMode.invisible,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Adapta [text] a la fuente estándar del PDF (Latin-1): sustituye
  /// tipografía común y descarta lo que no puede representarse.
  static String pdfSafeText(String text) {
    const replacements = {
      0x2018: "'", 0x2019: "'", 0x201A: "'", 0x201C: '"', 0x201D: '"', 0x201E: '"', //
      0x2013: '-', 0x2014: '-', 0x2022: '-', 0x2026: '...', 0x20AC: 'EUR', 0x00A0: ' ',
    };
    final out = StringBuffer();
    for (final rune in text.runes) {
      if (replacements[rune] case final r?) {
        out.write(r);
      } else if (rune == 0x09) {
        out.write(' ');
      } else if ((rune >= 0x20 && rune <= 0x7E) || (rune >= 0xA1 && rune <= 0xFF)) {
        out.writeCharCode(rune);
      } else {
        out.write(' ');
      }
    }
    return out.toString();
  }

  /// Hoja con la proporción de la imagen y el lado mayor de un A4.
  static pdf.PdfPageFormat _autoFormat(int width, int height) {
    final scale = _a4LongSide / math.max(width, height);
    return pdf.PdfPageFormat(width * scale, height * scale);
  }

  /// `pw.Document` de GridScan, cifrado con AES-256 si hay [password].
  static pw.Document _newDocument({String? title, String? password, PdfPermissionSet permissions = const PdfPermissionSet()}) {
    final doc = pw.Document(compress: true, title: title, creator: 'GridScan', producer: 'GridScan');
    if (password != null && password.isNotEmpty) {
      doc.document.encryption = PdfAes256Encryption(doc.document, userPassword: password, permissions: permissions);
    }
    return doc;
  }

  // ---------------------------------------------------------------------------
  // Reconstrucción de PDFs existentes
  // ---------------------------------------------------------------------------

  /// PDF con una imagen JPEG por página a tamaño [pageSizes] (en puntos).
  /// Se usa para recomprimir PDFs rasterizados y para proteger PDFs
  /// existentes; [texts] conserva su texto como capa invisible (buscable).
  static Future<Uint8List> jpegsToPdf(
    List<Uint8List> jpegs,
    List<({double width, double height})> pageSizes, {
    List<String?>? texts,
    String? password,
    PdfPermissionSet permissions = const PdfPermissionSet(),
  }) async {
    final doc = _newDocument(password: password, permissions: permissions);
    for (final (i, jpeg) in jpegs.indexed) {
      final size = pageSizes.elementAtOrNull(i) ?? (width: pdf.PdfPageFormat.a4.width, height: pdf.PdfPageFormat.a4.height);
      final image = pw.MemoryImage(jpeg);
      final text = texts?.elementAtOrNull(i);
      doc.addPage(
        pw.Page(
          pageFormat: pdf.PdfPageFormat(size.width, size.height),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Stack(
            children: [
              pw.Positioned.fill(child: pw.Image(image, fit: pw.BoxFit.fill)),
              if (text != null && text.trim().isNotEmpty)
                pw.Positioned.fill(child: _ocrLayer(text, Size(size.width, size.height))),
            ],
          ),
        ),
      );
    }
    return doc.save();
  }

  /// Convierte una página rasterizada (PNG/RGBA) a JPEG de [quality],
  /// opcionalmente reducida a [scale].
  static Uint8List rasterToJpeg(Uint8List png, int quality, {double scale = 1}) {
    var image = ImagePipeline.decode(png);
    if (scale < 0.999) {
      image = img.copyResize(image,
          width: math.max(1, (image.width * scale).round()), interpolation: img.Interpolation.average);
    }
    // Fondo blanco: los PNG del rasterizador pueden traer transparencia.
    final flat = img.Image(width: image.width, height: image.height);
    img.fill(flat, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(flat, image);
    return img.encodeJpg(flat, quality: quality);
  }

  // ---------------------------------------------------------------------------
  // Utilidades
  // ---------------------------------------------------------------------------

  /// Interpreta "1-3, 5, 8-6" (base 1) como índices base 0 en ese orden.
  /// Los intervalos invertidos se recorren hacia atrás.
  static List<int> parsePageRanges(String input, int pageCount) {
    final result = <int>[];
    final parts = input.split(RegExp(r'[,;\s]+')).where((s) => s.isNotEmpty);
    if (parts.isEmpty) throw const ValidationException('Indica qué páginas extraer (p. ej. 1-3, 5)');
    for (final part in parts) {
      final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(part);
      if (m == null) throw ValidationException('"$part" no es un intervalo válido');
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(2) ?? m.group(1)!);
      for (final n in [a, b]) {
        if (n < 1 || n > pageCount) {
          throw ValidationException('La página $n no existe (el PDF tiene $pageCount)');
        }
      }
      final step = a <= b ? 1 : -1;
      for (var n = a; n != b + step; n += step) {
        result.add(n - 1);
      }
    }
    return result;
  }
}
