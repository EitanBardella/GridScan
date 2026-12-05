import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/data/services/image_pipeline.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:image/image.dart' as img;

/// Documento sintético 400×500: papel grisáceo con sombra lateral (de 205 a
/// 115 de brillo), cinco renglones de texto oscuro y un sello rojo.
img.Image syntheticDocument() {
  const w = 400, h = 500;
  final image = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final light = 205 - (90 * x / w);
      image.setPixelRgb(x, y, light, light * 0.97, light * 0.9);
    }
  }
  for (var i = 0; i < 5; i++) {
    img.fillRect(image, x1: 40, y1: 80 + i * 40, x2: 360, y2: 86 + i * 40, color: img.ColorRgb8(35, 35, 40));
  }
  img.fillRect(image, x1: 260, y1: 380, x2: 340, y2: 440, color: img.ColorRgb8(170, 50, 50));
  return image;
}

RgbBuffer rgb(img.Image i) => RgbBuffer.fromImage(i);

/// Media del canal rojo en un rectángulo.
double meanAt(RgbBuffer b, int x0, int y0, int x1, int y1, [int c = 0]) {
  var sum = 0, n = 0;
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      sum += b.at(x, y, c);
      n++;
    }
  }
  return sum / n;
}

void main() {
  final doc = rgb(syntheticDocument());

  // Zonas de referencia: papel claro (izq.), papel en sombra (der.) y texto.
  double paperLight(RgbBuffer b) => meanAt(b, 10, 300, 40, 360);
  double paperShadow(RgbBuffer b) => meanAt(b, 360, 300, 395, 360);
  double ink(RgbBuffer b) => meanAt(b, 100, 81, 300, 85);

  group('magicColor', () {
    final out = ImagePipeline.magicColor(doc);

    test('blanquea el papel, también en la zona de sombra', () {
      expect(paperLight(doc), lessThan(210));
      expect(paperShadow(doc), lessThan(130));
      expect(paperLight(out), greaterThan(245));
      expect(paperShadow(out), greaterThan(240));
    });

    test('mantiene la tinta oscura y el sello rojo vivo', () {
      expect(ink(out), lessThan(80));
      final red = meanAt(out, 270, 390, 330, 430, 0);
      final green = meanAt(out, 270, 390, 330, 430, 1);
      expect(red - green, greaterThan(meanAt(doc, 270, 390, 330, 430, 0) - meanAt(doc, 270, 390, 330, 430, 1)),
          reason: 'la saturación del sello debe aumentar');
    });
  });

  group('blackAndWhite', () {
    final out = ImagePipeline.adaptiveThreshold(doc);

    test('produce solo blanco o negro', () {
      expect(out.pixels.toSet().difference({0, 255}), isEmpty);
    });

    test('elimina la sombra y conserva el texto', () {
      expect(paperLight(out), 255);
      expect(paperShadow(out), 255, reason: 'la sombra no debe ennegrecer el papel');
      expect(ink(out), 0);
    });
  });

  group('grayscale', () {
    final out = ImagePipeline.applyFilter(doc, ScanFilterType.grayscale);

    test('R = G = B en todos los píxeles', () {
      final p = out.pixels;
      for (var i = 0; i < p.length; i += 3) {
        if (p[i] != p[i + 1] || p[i] != p[i + 2]) fail('píxel ${i ~/ 3} no es gris');
      }
    });

    test('estira el contraste', () {
      expect(paperLight(out) - ink(out), greaterThan(paperLight(doc) - ink(doc)));
    });
  });

  group('render', () {
    final source = Uint8List.fromList(img.encodePng(syntheticDocument()));

    test('original sin rotación devuelve exactamente los mismos bytes', () {
      final out = ImagePipeline.render(source, filter: ScanFilterType.original);
      expect(identical(out.bytes, source) || _sameBytes(out.bytes, source), isTrue);
      expect((out.width, out.height), (400, 500));
    });

    test('rota 90° en sentido horario', () {
      final marked = img.Image(width: 4, height: 2);
      img.fill(marked, color: img.ColorRgb8(255, 255, 255));
      marked.setPixelRgb(0, 0, 255, 0, 0); // esquina superior izquierda roja
      final bytes = Uint8List.fromList(img.encodePng(marked));

      final out = ImagePipeline.render(bytes, filter: ScanFilterType.original, quarterTurns: 1);
      expect((out.width, out.height), (2, 4));
      final rotated = img.decodeJpg(out.bytes)!;
      // Tras girar a la derecha, la esquina sup. izq. pasa a la sup. der.
      expect(rotated.getPixel(1, 0).r, greaterThan(150));
      expect(rotated.getPixel(1, 0).g, lessThan(120));
      expect(rotated.getPixel(0, 3).g, greaterThan(200));
    });

    test('cuatro cuartos de vuelta equivalen a no rotar', () {
      final out = ImagePipeline.render(source, filter: ScanFilterType.original, quarterTurns: 4);
      expect(_sameBytes(out.bytes, source), isTrue);
    });

    test('limita el lado mayor', () {
      final big = Uint8List.fromList(img.encodeJpg(img.Image(width: 1200, height: 600)));
      final out = ImagePipeline.render(big, filter: ScanFilterType.grayscale, maxDimension: 300);
      expect((out.width, out.height), (300, 150));
    });

    test('bytes que no son imagen → FormatException', () {
      expect(
        () => ImagePipeline.render(Uint8List.fromList([1, 2, 3]), filter: ScanFilterType.magicColor),
        throwsFormatException,
      );
    });
  });

  test('composeIdCard coloca anverso y reverso en un A4', () {
    Uint8List card(int r, int g, int b) {
      final c = img.Image(width: 856, height: 540);
      img.fill(c, color: img.ColorRgb8(r, g, b));
      return Uint8List.fromList(img.encodeJpg(c));
    }

    final page = img.decodeJpg(ImagePipeline.composeIdCard(card(200, 30, 30), card(30, 30, 200)))!;
    expect((page.width, page.height), (1654, 2339)); // A4 a 200 ppp
    final front = page.getPixel(page.width ~/ 2, (page.height * 0.18).round() + 200);
    final back = page.getPixel(page.width ~/ 2, (page.height * 0.55).round() + 200);
    expect(front.r, greaterThan(150));
    expect(back.b, greaterThan(150));
    expect(page.getPixel(20, 20).r, greaterThan(240)); // margen blanco
  });
}

bool _sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
