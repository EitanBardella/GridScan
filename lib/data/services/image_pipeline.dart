import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../domain/domain.dart';

/// Resultado de renderizar una página.
typedef RenderedImage = ({Uint8List bytes, int width, int height});

/// Procesado de imagen puro y síncrono, pensado para ejecutarse dentro de
/// `Isolate.run`. Todas las operaciones trabajan sobre búferes RGB de 8 bits
/// (sin objetos `Pixel`) para que sean viables con fotos de varios megapíxeles.
abstract final class ImagePipeline {
  /// Lado mayor máximo de la imagen procesada (A4 a 300 ppp).
  static const int defaultMaxDimension = 3508;
  static const int jpegQuality = 90;

  // ---------------------------------------------------------------------------
  // Entrada principal
  // ---------------------------------------------------------------------------

  /// Aplica rotación ([quarterTurns], horario) y [filter] a [source].
  ///
  /// Con [ScanFilterType.original] y sin rotación devuelve los mismos bytes
  /// (copia limpia, sin recomprimir).
  static RenderedImage render(
    Uint8List source, {
    required ScanFilterType filter,
    int quarterTurns = 0,
    int maxDimension = defaultMaxDimension,
    int brightness = 0,
    int contrast = 0,
  }) {
    final turns = quarterTurns % 4;
    final adjusted = brightness != 0 || contrast != 0;
    if (filter == ScanFilterType.original && turns == 0 && !adjusted) {
      final info = img.findDecoderForData(source)?.startDecode(source);
      if (info != null) {
        return (bytes: source, width: info.width, height: info.height);
      }
    }

    var image = decode(source);
    image = limitSize(image, maxDimension);
    if (turns != 0) image = img.copyRotate(image, angle: 90 * turns);

    final rgb = RgbBuffer.fromImage(image);
    final out = adjust(applyFilter(rgb, filter), brightness: brightness, contrast: contrast);
    return (
      bytes: img.encodeJpg(out.toImage(), quality: jpegQuality),
      width: out.width,
      height: out.height,
    );
  }

  /// Decodifica respetando la orientación EXIF.
  static img.Image decode(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const FormatException('Formato de imagen no soportado');
    }
    return img.bakeOrientation(decoded);
  }

  static img.Image limitSize(img.Image image, int maxDimension) {
    final longest = math.max(image.width, image.height);
    if (longest <= maxDimension) return image;
    return image.width >= image.height
        ? img.copyResize(image, width: maxDimension, interpolation: img.Interpolation.average)
        : img.copyResize(image, height: maxDimension, interpolation: img.Interpolation.average);
  }

  /// Rota (horario) y recodifica, sin filtro. Útil para el recortador.
  static Uint8List rotateJpeg(Uint8List source, int quarterTurns) {
    var image = decode(source);
    final turns = quarterTurns % 4;
    if (turns != 0) image = img.copyRotate(image, angle: 90 * turns);
    return img.encodeJpg(image, quality: 95);
  }

  // ---------------------------------------------------------------------------
  // Filtros
  // ---------------------------------------------------------------------------

  static RgbBuffer applyFilter(RgbBuffer src, ScanFilterType filter) {
    return switch (filter) {
      ScanFilterType.original => src,
      ScanFilterType.grayscale => sharpen(stretchContrast(grayscale(src)), amount: 0.6),
      ScanFilterType.magicColor => magicColor(src),
      ScanFilterType.enhanced => sharpen(stretchContrast(src), amount: 0.8),
      ScanFilterType.blackAndWhite => adaptiveThreshold(src),
    };
  }

  /// Brillo y contraste manuales (−100…100) mediante una tabla de 256
  /// valores. Se aplica después del filtro.
  static RgbBuffer adjust(RgbBuffer src, {int brightness = 0, int contrast = 0}) {
    if (brightness == 0 && contrast == 0) return src;
    final lut = adjustmentLut(brightness: brightness, contrast: contrast);
    final out = Uint8List(src.pixels.length);
    for (var i = 0; i < out.length; i++) {
      out[i] = lut[src.pixels[i]];
    }
    return RgbBuffer(src.width, src.height, out);
  }

  /// Curva de [adjust]: contraste alrededor del gris medio (fórmula clásica
  /// de 259) y desplazamiento de brillo de hasta ±128 niveles.
  static Uint8List adjustmentLut({int brightness = 0, int contrast = 0}) {
    final c = contrast.clamp(-100, 100) * 2.55;
    final factor = (259 * (c + 255)) / (255 * (259 - c));
    final shift = brightness.clamp(-100, 100) * 1.28;
    return Uint8List.fromList([
      for (var v = 0; v < 256; v++) (factor * (v - 128) + 128 + shift).round().clamp(0, 255),
    ]);
  }

  /// Luminancia BT.601 en enteros.
  static int _luma(int r, int g, int b) => (r * 299 + g * 587 + b * 114) ~/ 1000;

  static RgbBuffer grayscale(RgbBuffer src) {
    final out = Uint8List(src.pixels.length);
    final p = src.pixels;
    for (var i = 0; i < p.length; i += 3) {
      final y = _luma(p[i], p[i + 1], p[i + 2]);
      out[i] = y;
      out[i + 1] = y;
      out[i + 2] = y;
    }
    return RgbBuffer(src.width, src.height, out);
  }

  /// Estira el histograma de luminancia entre los percentiles 1 % y 99 %.
  static RgbBuffer stretchContrast(RgbBuffer src, {double low = 0.01, double high = 0.99}) {
    final p = src.pixels;
    final hist = List<int>.filled(256, 0);
    for (var i = 0; i < p.length; i += 3) {
      hist[_luma(p[i], p[i + 1], p[i + 2])]++;
    }
    final total = src.width * src.height;
    int percentile(double q) {
      final target = (total * q).round();
      var acc = 0;
      for (var v = 0; v < 256; v++) {
        acc += hist[v];
        if (acc >= target) return v;
      }
      return 255;
    }

    final lo = percentile(low);
    final hi = percentile(high);
    if (hi - lo < 8) return src;
    final lut = Uint8List(256);
    for (var v = 0; v < 256; v++) {
      lut[v] = ((v - lo) * 255 / (hi - lo)).round().clamp(0, 255);
    }
    final out = Uint8List(p.length);
    for (var i = 0; i < p.length; i++) {
      out[i] = lut[p[i]];
    }
    return RgbBuffer(src.width, src.height, out);
  }

  /// Máscara de enfoque 3×3 (laplaciano) mezclada con [amount].
  static RgbBuffer sharpen(RgbBuffer src, {double amount = 0.7}) {
    final w = src.width, h = src.height, p = src.pixels;
    if (w < 3 || h < 3) return src;
    final out = Uint8List.fromList(p);
    final row = w * 3;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        final i = y * row + x * 3;
        for (var c = 0; c < 3; c++) {
          final center = p[i + c];
          final lap = 4 * center - p[i + c - 3] - p[i + c + 3] - p[i + c - row] - p[i + c + row];
          out[i + c] = (center + amount * lap).round().clamp(0, 255);
        }
      }
    }
    return RgbBuffer(w, h, out);
  }

  /// "Magic Color": normaliza la iluminación dividiendo cada canal por una
  /// estimación del fondo (papel), de modo que el papel queda blanco y sin
  /// tinte gris ni sombras; después aviva la saturación y enfoca.
  static RgbBuffer magicColor(RgbBuffer src) {
    final w = src.width, h = src.height, p = src.pixels;
    final bg = estimateBackground(src);
    final out = Uint8List(p.length);
    for (var i = 0; i < p.length; i += 3) {
      // División por el fondo + ligera curva para oscurecer la tinta.
      final r = _whiten(p[i], bg[i]);
      final g = _whiten(p[i + 1], bg[i + 1]);
      final b = _whiten(p[i + 2], bg[i + 2]);
      // Saturación ×1.35 respecto a la luminancia.
      final y = _luma(r, g, b);
      out[i] = (y + (r - y) * 1.35).round().clamp(0, 255);
      out[i + 1] = (y + (g - y) * 1.35).round().clamp(0, 255);
      out[i + 2] = (y + (b - y) * 1.35).round().clamp(0, 255);
    }
    return sharpen(RgbBuffer(w, h, out), amount: 0.5);
  }

  static int _whiten(int value, int background) {
    final ratio = value / math.max(background, 24);
    if (ratio >= 0.9) return 255; // papel limpio
    return (math.pow(ratio, 1.25) * 255).round().clamp(0, 255);
  }

  /// Iluminación del papel a resolución completa (RGB).
  ///
  /// Se reduce la imagen ~32× tomando el máximo de cada bloque (el papel, no
  /// la tinta), se suaviza y se interpola bilinealmente al tamaño original.
  static Uint8List estimateBackground(RgbBuffer src) {
    final w = src.width, h = src.height;
    const factor = 32;
    final sw = math.max(1, (w / factor).ceil());
    final sh = math.max(1, (h / factor).ceil());

    // Reducción por bloques tomando el percentil alto (≈ papel) de cada bloque.
    var small = Uint8List(sw * sh * 3);
    final p = src.pixels;
    for (var by = 0; by < sh; by++) {
      for (var bx = 0; bx < sw; bx++) {
        final x0 = bx * factor, y0 = by * factor;
        final x1 = math.min(w, x0 + factor), y1 = math.min(h, y0 + factor);
        var mr = 0, mg = 0, mb = 0;
        // Muestreo cada 2 px: suficiente para el máximo de un bloque.
        for (var y = y0; y < y1; y += 2) {
          for (var x = x0; x < x1; x += 2) {
            final i = (y * w + x) * 3;
            if (p[i] > mr) mr = p[i];
            if (p[i + 1] > mg) mg = p[i + 1];
            if (p[i + 2] > mb) mb = p[i + 2];
          }
        }
        final o = (by * sw + bx) * 3;
        small[o] = mr;
        small[o + 1] = mg;
        small[o + 2] = mb;
      }
    }
    // El máximo por bloque ya descarta la tinta fina; el suavizado evita
    // escalones entre bloques sin desplazar el brillo en los degradados.
    small = _boxBlur(small, sw, sh);

    // Interpolación bilineal a tamaño completo (índices por columna
    // precalculados: es el bucle más caliente del filtro).
    final xs0 = Int32List(w), xs1 = Int32List(w);
    final txs = Float64List(w);
    for (var x = 0; x < w; x++) {
      final fx = ((x + 0.5) / factor - 0.5).clamp(0.0, sw - 1.0);
      final x0 = fx.floor();
      xs0[x] = x0 * 3;
      xs1[x] = math.min(x0 + 1, sw - 1) * 3;
      txs[x] = fx - x0;
    }
    final out = Uint8List(w * h * 3);
    var o = 0;
    for (var y = 0; y < h; y++) {
      final fy = ((y + 0.5) / factor - 0.5).clamp(0.0, sh - 1.0);
      final y0 = fy.floor();
      final r0 = y0 * sw * 3, r1 = math.min(y0 + 1, sh - 1) * sw * 3;
      final ty = fy - y0, iy = 1 - ty;
      for (var x = 0; x < w; x++) {
        final a0 = r0 + xs0[x], a1 = r0 + xs1[x], b0 = r1 + xs0[x], b1 = r1 + xs1[x];
        final tx = txs[x], ix = 1 - tx;
        final wa0 = ix * iy, wa1 = tx * iy, wb0 = ix * ty, wb1 = tx * ty;
        out[o++] = (small[a0] * wa0 + small[a1] * wa1 + small[b0] * wb0 + small[b1] * wb1).round();
        out[o++] = (small[a0 + 1] * wa0 + small[a1 + 1] * wa1 + small[b0 + 1] * wb0 + small[b1 + 1] * wb1).round();
        out[o++] = (small[a0 + 2] * wa0 + small[a1 + 2] * wa1 + small[b0 + 2] * wb0 + small[b1 + 2] * wb1).round();
      }
    }
    return out;
  }

  static Uint8List _boxBlur(Uint8List src, int w, int h) {
    final out = Uint8List(src.length);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        for (var c = 0; c < 3; c++) {
          var sum = 0, n = 0;
          for (var dy = -1; dy <= 1; dy++) {
            final yy = y + dy;
            if (yy < 0 || yy >= h) continue;
            for (var dx = -1; dx <= 1; dx++) {
              final xx = x + dx;
              if (xx < 0 || xx >= w) continue;
              sum += src[(yy * w + xx) * 3 + c];
              n++;
            }
          }
          out[(y * w + x) * 3 + c] = sum ~/ n;
        }
      }
    }
    return out;
  }

  /// Umbralización adaptativa de Bradley–Roth con imagen integral: cada píxel
  /// se compara con la media de su vecindario (≈1/12 del ancho), lo que
  /// elimina sombras y degradados de iluminación en documentos de texto.
  static RgbBuffer adaptiveThreshold(RgbBuffer src, {double sensitivity = 0.15}) {
    final w = src.width, h = src.height, p = src.pixels;
    final lum = Uint8List(w * h);
    for (var i = 0, j = 0; j < lum.length; i += 3, j++) {
      lum[j] = _luma(p[i], p[i + 1], p[i + 2]);
    }
    // Imagen integral (w+1)×(h+1). Máx. 255 × 8,7 Mpx cabe en Uint32.
    final iw = w + 1;
    final integral = Uint32List(iw * (h + 1));
    for (var y = 0; y < h; y++) {
      var rowSum = 0;
      for (var x = 0; x < w; x++) {
        rowSum += lum[y * w + x];
        integral[(y + 1) * iw + x + 1] = integral[y * iw + x + 1] + rowSum;
      }
    }
    final half = math.max(4, w ~/ 24);
    final out = Uint8List(p.length);
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - half), y1 = math.min(h, y + half + 1);
      for (var x = 0; x < w; x++) {
        final x0 = math.max(0, x - half), x1 = math.min(w, x + half + 1);
        final count = (x1 - x0) * (y1 - y0);
        final sum = integral[y1 * iw + x1] - integral[y0 * iw + x1] - integral[y1 * iw + x0] + integral[y0 * iw + x0];
        final v = lum[y * w + x] * count <= sum * (1 - sensitivity) ? 0 : 255;
        final o = (y * w + x) * 3;
        out[o] = v;
        out[o + 1] = v;
        out[o + 2] = v;
      }
    }
    return RgbBuffer(w, h, out);
  }

  // ---------------------------------------------------------------------------
  // Firma
  // ---------------------------------------------------------------------------

  /// Compone [signaturePng] (con transparencia) sobre [base]. [left], [top]
  /// y [width] son fracciones (0–1) del tamaño de la imagen base; el alto se
  /// deriva de la proporción de la firma.
  static img.Image stampSignature(
    img.Image base,
    Uint8List signaturePng, {
    required double left,
    required double top,
    required double width,
  }) {
    final decoded = img.decodePng(signaturePng);
    if (decoded == null) throw const FormatException('La firma no es un PNG válido');
    final signature = decoded.numChannels == 4 ? decoded : decoded.convert(numChannels: 4);
    final targetW = math.max(1, (base.width * width).round());
    final targetH = math.max(1, (targetW * signature.height / signature.width).round());
    final resized = img.copyResize(
      signature,
      width: targetW,
      height: targetH,
      interpolation: img.Interpolation.average,
    );
    final out = base.numChannels == 3 ? img.Image.from(base) : base.convert(numChannels: 3);
    img.compositeImage(
      out,
      resized,
      dstX: (base.width * left).round(),
      dstY: (base.height * top).round(),
    );
    return out;
  }

  /// Estampa la firma sobre la fuente de una página y vuelve a aplicar su
  /// filtro. La firma se compone dos veces: sobre la fuente (para que
  /// sobreviva a futuros cambios de filtro) y sobre el resultado filtrado
  /// (para conservar el color real de la tinta).
  ///
  /// Devuelve la nueva fuente (JPEG, rotación ya aplicada) y, si el filtro
  /// no es "Original", la imagen procesada.
  static ({Uint8List source, RenderedImage? processed}) signPage(
    Uint8List source,
    Uint8List signaturePng, {
    required ScanFilterType filter,
    required int quarterTurns,
    required double left,
    required double top,
    required double width,
    int maxDimension = defaultMaxDimension,
    int brightness = 0,
    int contrast = 0,
  }) {
    var base = limitSize(decode(source), maxDimension);
    final turns = quarterTurns % 4;
    if (turns != 0) base = img.copyRotate(base, angle: 90 * turns);
    final signed = stampSignature(base, signaturePng, left: left, top: top, width: width);
    final signedSource = img.encodeJpg(signed, quality: 95);
    final adjusted = brightness != 0 || contrast != 0;
    if (filter == ScanFilterType.original && !adjusted) return (source: signedSource, processed: null);

    final filtered = adjust(applyFilter(RgbBuffer.fromImage(signed), filter),
            brightness: brightness, contrast: contrast)
        .toImage();
    final restamped = stampSignature(filtered, signaturePng, left: left, top: top, width: width);
    return (
      source: signedSource,
      processed: (
        bytes: img.encodeJpg(restamped, quality: jpegQuality),
        width: restamped.width,
        height: restamped.height,
      ),
    );
  }

  /// Censura destructiva: rellena de negro las zonas [areas] (fracciones
  /// 0–1 de la imagen tal como se ve, ya rotada) sobre la fuente y vuelve a
  /// aplicar filtro y ajustes. Devuelve la nueva fuente (JPEG sin las zonas
  /// originales) y, si corresponde, la imagen procesada.
  static ({Uint8List source, RenderedImage? processed}) redactPage(
    Uint8List source, {
    required List<NormalizedRect> areas,
    required ScanFilterType filter,
    required int quarterTurns,
    int brightness = 0,
    int contrast = 0,
    int maxDimension = defaultMaxDimension,
  }) {
    if (areas.isEmpty) throw const FormatException('No hay zonas que censurar');
    var base = limitSize(decode(source), maxDimension);
    final turns = quarterTurns % 4;
    if (turns != 0) base = img.copyRotate(base, angle: 90 * turns);
    final redacted = fillAreas(RgbBuffer.fromImage(base), areas);
    final redactedSource = img.encodeJpg(redacted.toImage(), quality: 95);
    final adjusted = brightness != 0 || contrast != 0;
    if (filter == ScanFilterType.original && !adjusted) {
      return (source: redactedSource, processed: null);
    }
    // El filtro (p. ej. Magic Color aclara el fondo) no debe "levantar" el
    // negro: se vuelve a rellenar sobre el resultado.
    final filtered = adjust(applyFilter(redacted, filter), brightness: brightness, contrast: contrast);
    final out = fillAreas(filtered, areas);
    return (
      source: redactedSource,
      processed: (bytes: img.encodeJpg(out.toImage(), quality: jpegQuality), width: out.width, height: out.height),
    );
  }

  /// Rellena [areas] de negro puro (0,0,0) sobre una copia de [src].
  static RgbBuffer fillAreas(RgbBuffer src, List<NormalizedRect> areas) {
    final out = Uint8List.fromList(src.pixels);
    for (final a in areas) {
      final x0 = (a.left * src.width).floor().clamp(0, src.width);
      final y0 = (a.top * src.height).floor().clamp(0, src.height);
      final x1 = ((a.left + a.width) * src.width).ceil().clamp(0, src.width);
      final y1 = ((a.top + a.height) * src.height).ceil().clamp(0, src.height);
      for (var y = y0; y < y1; y++) {
        out.fillRange((y * src.width + x0) * 3, (y * src.width + x1) * 3, 0);
      }
    }
    return RgbBuffer(src.width, src.height, out);
  }

  // ---------------------------------------------------------------------------
  // DNI / tarjetas
  // ---------------------------------------------------------------------------

  /// Anverso y reverso a tamaño real (ID-1, 85,6 × 54 mm) centrados en una
  /// hoja A4 a [dpi] ppp. Devuelve un JPEG.
  static Uint8List composeIdCard(Uint8List front, Uint8List back, {int dpi = 200}) {
    int mm(double v) => (v / 25.4 * dpi).round();
    final pageW = mm(210), pageH = mm(297);
    final cardW = mm(85.6), cardH = mm(54);
    final page = img.Image(width: pageW, height: pageH);
    img.fill(page, color: img.ColorRgb8(255, 255, 255));

    void place(Uint8List bytes, int top) {
      var card = decode(bytes);
      // Las tarjetas se guardan apaisadas.
      if (card.height > card.width) card = img.copyRotate(card, angle: 90);
      final scale = math.min(cardW / card.width, cardH / card.height);
      final w = (card.width * scale).round(), h = (card.height * scale).round();
      final resized = img.copyResize(card, width: w, height: h, interpolation: img.Interpolation.average);
      img.compositeImage(page, resized, dstX: (pageW - w) ~/ 2, dstY: top + (cardH - h) ~/ 2);
    }

    place(front, (pageH * 0.18).round());
    place(back, (pageH * 0.55).round());
    return img.encodeJpg(page, quality: jpegQuality);
  }
}

/// Rectángulo en fracciones (0–1) del ancho y alto de una imagen.
class NormalizedRect {
  const NormalizedRect(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  @override
  String toString() => 'NormalizedRect($left, $top, $width, $height)';
}

/// Imagen RGB de 8 bits por canal, empaquetada.
class RgbBuffer {
  RgbBuffer(this.width, this.height, this.pixels)
      : assert(pixels.length == width * height * 3);

  factory RgbBuffer.fromImage(img.Image image) {
    final rgb = image.numChannels == 3 && image.format == img.Format.uint8
        ? image
        : image.convert(numChannels: 3, format: img.Format.uint8);
    return RgbBuffer(rgb.width, rgb.height, rgb.getBytes(order: img.ChannelOrder.rgb));
  }

  final int width;
  final int height;
  final Uint8List pixels;

  img.Image toImage() => img.Image.fromBytes(
        width: width,
        height: height,
        bytes: pixels.buffer,
        bytesOffset: pixels.offsetInBytes,
        numChannels: 3,
        order: img.ChannelOrder.rgb,
      );

  /// Canal [c] (0=R, 1=G, 2=B) del píxel (x, y).
  int at(int x, int y, [int c = 0]) => pixels[(y * width + x) * 3 + c];
}
