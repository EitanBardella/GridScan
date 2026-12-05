import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Genera páginas JPEG sintéticas (hoja blanca con "líneas de texto").
///
/// Lo usan los datos de ejemplo y la captura simulada de la cámara hasta que
/// se conecte el motor real. Es una función pura, apta para `Isolate.run`.
abstract final class PlaceholderPageRenderer {
  static const int pageWidth = 595;
  static const int pageHeight = 842;
  static const int idWidth = 856;
  static const int idHeight = 540;

  static Uint8List render({required int seed, bool isIdCard = false}) {
    final w = isIdCard ? idWidth : pageWidth;
    final h = isIdCard ? idHeight : pageHeight;
    final page = img.Image(width: w, height: h);
    img.fill(page, color: img.ColorRgb8(255, 255, 255));

    final accent = [
      img.ColorRgb8(37, 99, 235),
      img.ColorRgb8(6, 182, 212),
      img.ColorRgb8(148, 55, 0),
    ][seed.abs() % 3];
    final line = img.ColorRgb8(195, 198, 215);

    img.fillRect(page, x1: 40, y1: 40, x2: w - 40, y2: 64, color: accent);
    var y = 100;
    var n = seed.abs();
    while (y < h - 50) {
      n = (n * 1103515245 + 12345) & 0x7fffffff;
      final len = (w - 80) * (55 + n % 45) ~/ 100;
      img.fillRect(page, x1: 40, y1: y, x2: 40 + len, y2: y + 6, color: line);
      y += 22;
    }
    return img.encodeJpg(page, quality: 80);
  }
}
