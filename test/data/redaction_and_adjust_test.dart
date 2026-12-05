import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/data/repositories/document_repository_impl.dart';
import 'package:gridscan/data/services/image_filter_service.dart';
import 'package:gridscan/data/services/image_pipeline.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:image/image.dart' as img;

import '../helpers/test_env.dart';

/// Imagen blanca con un "dato sensible" (rectángulo rojo saturado).
Uint8List _sensitive({int w = 400, int h = 300}) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(250, 250, 250));
  img.fillRect(image, x1: 100, y1: 100, x2: 300, y2: 160, color: img.ColorRgb8(220, 30, 30));
  return img.encodePng(image);
}

/// Máximo valor de canal dentro de la zona [x0,x1)×[y0,y1).
int _maxChannel(img.Image i, int x0, int y0, int x1, int y1) {
  var m = 0;
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x < x1; x++) {
      final p = i.getPixel(x, y);
      for (final v in [p.r, p.g, p.b]) {
        if (v > m) m = v.toInt();
      }
    }
  }
  return m;
}

void main() {
  group('Censura destructiva (ImagePipeline)', () {
    const area = NormalizedRect(0.2, 0.3, 0.6, 0.25); // x 80–320, y 90–165

    test('fillAreas pone a 0 exactamente los píxeles de la zona', () {
      final src = RgbBuffer.fromImage(img.decodePng(_sensitive())!);
      final out = ImagePipeline.fillAreas(src, [area]).toImage();
      expect(_maxChannel(out, 80, 90, 320, 165), 0);
      // Fuera de la zona no cambia nada.
      expect(out.getPixel(10, 10).r, 250);
      expect(out.getPixel(350, 250).g, 250);
      expect(src.at(150, 120), 220, reason: 'no muta el búfer de entrada');
    });

    for (final filter in [ScanFilterType.original, ScanFilterType.magicColor, ScanFilterType.blackAndWhite]) {
      test('redactPage con ${filter.name}: fuente y procesada quedan negras', () {
        final out = ImagePipeline.redactPage(_sensitive(), areas: [area], filter: filter, quarterTurns: 0);
        // JPEG: se tolera un ruido mínimo de compresión.
        final source = img.decodeJpg(out.source)!;
        expect(_maxChannel(source, 84, 94, 316, 161), lessThan(12));
        final processed = out.processed;
        if (filter == ScanFilterType.original) {
          expect(processed, isNull);
        } else {
          expect(_maxChannel(img.decodeJpg(processed!.bytes)!, 84, 94, 316, 161), lessThan(12));
        }
      });
    }

    test('las zonas se interpretan sobre la imagen ya rotada', () {
      // 400×300 girada 90° → 300×400; la zona cubre la mitad superior.
      final out = ImagePipeline.redactPage(
        _sensitive(),
        areas: const [NormalizedRect(0, 0, 1, 0.5)],
        filter: ScanFilterType.original,
        quarterTurns: 1,
      );
      final i = img.decodeJpg(out.source)!;
      expect((i.width, i.height), (300, 400));
      expect(_maxChannel(i, 2, 2, 298, 195), lessThan(12));
      expect(i.getPixel(150, 390).r, greaterThan(200));
    });
  });

  group('Brillo y contraste', () {
    test('la tabla es la identidad sin ajustes y monótona con ellos', () {
      expect(ImagePipeline.adjustmentLut(), [for (var v = 0; v < 256; v++) v]);
      final brighter = ImagePipeline.adjustmentLut(brightness: 50);
      expect(brighter[100], greaterThan(100));
      final contrast = ImagePipeline.adjustmentLut(contrast: 60);
      expect(contrast[64], lessThan(64));
      expect(contrast[192], greaterThan(192));
      expect(contrast[128], 128);
      final lut = ImagePipeline.adjustmentLut(brightness: -40, contrast: 80);
      for (var v = 1; v < 256; v++) {
        expect(lut[v], greaterThanOrEqualTo(lut[v - 1]));
      }
    });

    test('render aplica el ajuste incluso con filtro Original', () {
      final source = _sensitive();
      final plain = ImagePipeline.render(source, filter: ScanFilterType.original);
      expect(identical(plain.bytes, source), isTrue, reason: 'sin ajustes no recomprime');
      final darker = ImagePipeline.render(source, filter: ScanFilterType.original, brightness: -60);
      expect(img.decodeJpg(darker.bytes)!.getPixel(10, 10).r, lessThan(200));
    });
  });

  group('ImageFilterService + repositorio', () {
    late TestEnv env;
    late ImageFilterService filters;
    late DocumentRepositoryImpl repo;

    setUp(() async {
      env = await TestEnv.create();
      filters = ImageFilterService(storage: env.storage);
      repo = DocumentRepositoryImpl(database: env.database, storage: env.storage);
    });

    Future<ScannedPage> stored({ScanFilterType filter = ScanFilterType.magicColor}) async {
      final original = await env.storage.saveOriginalImage(documentId: 'doc', pageId: 'p1', bytes: _sensitive());
      var page = ScannedPage(
        id: 'p1',
        documentId: 'doc',
        order: 0,
        originalImagePath: original,
        ocrText: 'DNI 30.123.456',
        createdAt: DateTime(2026),
      );
      page = await filters.render(page, filter: filter);
      final doc = expectSuccess(await repo.saveDocument(env.makeDocument('doc', pages: [page])));
      return doc.pages.single;
    }

    test('censurar sustituye el original, borra los archivos previos y el OCR', () async {
      final page = await stored();
      final before = page.filePaths;
      final redacted = await filters.redact(page, const [NormalizedRect(0.2, 0.3, 0.6, 0.25)]);
      final saved = expectSuccess(await repo.updatePage(redacted));

      expect(saved.ocrText, isNull, reason: 'obliga a re-escanear');
      expect(saved.croppedImagePath, isNull);
      expect(saved.originalImagePath, isNot(page.originalImagePath));
      expect(saved.filter, ScanFilterType.magicColor);
      for (final path in before) {
        expect(File(path).existsSync(), isFalse, reason: 'el dato no debe sobrevivir en $path');
      }
      // Volver a "Original" o cambiar de filtro no recupera el dato.
      final reverted = expectSuccess(await repo.updatePage(await filters.render(saved, filter: ScanFilterType.original)));
      final shown = img.decodeImage(File(reverted.displayImagePath).readAsBytesSync())!;
      expect(_maxChannel(shown, 84, 94, 316, 161), lessThan(12));
    });

    test('brillo y contraste se guardan y sobreviven al cambio de filtro', () async {
      final page = await stored(filter: ScanFilterType.original);
      final adjusted = expectSuccess(await repo.updatePage(await filters.adjust(page, brightness: 30, contrast: -20)));
      expect((adjusted.brightness, adjusted.contrast), (30, -20));
      expect(adjusted.processedImagePath, isNotNull);

      final reloaded = expectSuccess(await repo.getDocumentById('doc')).pages.single;
      expect((reloaded.brightness, reloaded.contrast), (30, -20));

      final gray = await filters.render(reloaded, filter: ScanFilterType.grayscale);
      expect((gray.brightness, gray.contrast), (30, -20));

      final reset = await filters.adjust(gray, brightness: 0, contrast: 0);
      expect(reset.hasAdjustments, isFalse);
    });
  });
}
