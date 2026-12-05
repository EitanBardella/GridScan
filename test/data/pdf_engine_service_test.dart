import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:gridscan/data/services/pdf_engine_service.dart';
import 'package:gridscan/data/services/pdf_toolkit.dart';
import 'package:image/image.dart' as img;
import 'package:gridscan/data/services/pdfium_toolkit.dart';

import '../helpers/test_env.dart';

/// Rasterizador falso: una imagen ruidosa grande por página.
class _FakeRasterizer implements PdfRasterizer {
  @override
  Stream<Uint8List> rasterize(Uint8List pdf, {required double dpi, List<int>? pages}) async* {
    final count = await PdfiumToolkit.pageCount(pdf);
    for (final i in pages ?? [for (var i = 0; i < count; i++) i]) {
      if (i >= count) return;
      final image = img.Image(width: 400, height: 560);
      img.fill(image, color: img.ColorRgb8(250, 250, 250));
      yield img.encodePng(image);
    }
  }
}

/// Rasterizador con páginas ruidosas grandes (difíciles de comprimir).
class _NoisyRasterizer implements PdfRasterizer {
  @override
  Stream<Uint8List> rasterize(Uint8List pdf, {required double dpi, List<int>? pages}) async* {
    final count = await PdfiumToolkit.pageCount(pdf);
    for (final _ in pages ?? [for (var i = 0; i < count; i++) i]) {
      final image = img.decodeJpg(jpeg(1240, 1754))!;
      yield img.encodePng(image, level: 1);
    }
  }
}

Future<Uint8List> _pdf(int pages, {PdfExportOptions options = const PdfExportOptions()}) =>
    PdfEngineService().imagesToPdf([for (var i = 0; i < pages; i++) jpeg(600 + i * 10, 800)], options);

Future<List<({double width, double height})>> _sizes(Uint8List bytes) => PdfiumToolkit.pageSizes(bytes);

Future<String> _pageSizeKey(Uint8List bytes) async {
  final p = (await _sizes(bytes)).first;
  return '${p.width.round()}x${p.height.round()}';
}

/// Texto nativo de las páginas (todas o [page]), como lo ve un lector.
Future<String> _text(Uint8List bytes, {int? page, String? password}) async =>
    (await PdfiumToolkit.pageTexts(bytes, password: password, pages: page == null ? null : [page])).join('\n');

/// Píxeles de la primera página a baja resolución.
Future<List<int>> _render(Uint8List bytes) =>
    PdfiumToolkit.use(bytes, (doc) async => (await PdfiumToolkit.renderPage(doc, 0, dpi: 36)).toUint8List().toList());

void main() {
  final engine = PdfEngineService();

  group('Generación', () {
    test('una página por imagen y cabecera PDF válida', () async {
      final bytes = await _pdf(3);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(await PdfiumToolkit.pageCount(bytes), 3);
    });

    test('tamaños de hoja: auto conserva la proporción, A4 y Carta son estándar', () async {
      final image = jpeg(1000, 500); // apaisada
      final auto = await engine.imagesToPdf([image], const PdfExportOptions());
      final a4 = await engine.imagesToPdf([image], const PdfExportOptions(pageSize: PdfPageSize.a4));
      final letter = await engine.imagesToPdf([image], const PdfExportOptions(pageSize: PdfPageSize.letter));

      final autoSize = (await _sizes(auto)).first;
      expect(autoSize.width / autoSize.height, closeTo(2, 0.01));
      expect(await _pageSizeKey(a4), '842x595');
      expect(await _pageSizeKey(letter), '792x612');
    });

    test('la calidad baja produce un PDF más liviano', () async {
      final images = [jpeg(2400, 3200)];
      final high = await engine.imagesToPdf(images, const PdfExportOptions());
      final low = await engine.imagesToPdf(images, const PdfExportOptions(quality: PdfQuality.low));
      expect(low.length, lessThan(high.length));
    });

    test('con contraseña queda cifrado y se abre solo con ella', () async {
      final bytes = await _pdf(2, options: const PdfExportOptions(password: 's3creta'));
      expect(await PdfiumToolkit.isEncrypted(bytes), isTrue);
      await expectLater(PdfiumToolkit.pageCount(bytes), throwsA(isA<PdfPasswordException>()));
      await expectLater(PdfiumToolkit.pageCount(bytes, password: 'mal'), throwsA(isA<PdfPasswordException>()));
      expect(await PdfiumToolkit.pageCount(bytes, password: 's3creta'), 2);
    });

    test('sin páginas lanza un error de dominio', () async {
      expect(engine.imagesToPdf([], const PdfExportOptions()), throwsA(isA<PdfProcessingException>()));
    });
  });

  group('Toolkit', () {
    test('unir conserva todas las páginas en orden', () async {
      final a = await _pdf(2);
      final b = await engine.imagesToPdf([jpeg(1000, 500)], const PdfExportOptions());
      final merged = await engine.merge([a, b]);
      final sizes = await _sizes(merged);
      expect(sizes, hasLength(3));
      // La tercera página viene del PDF apaisado.
      expect(sizes[2].width, greaterThan(sizes[2].height));
      expect(sizes[0].width, lessThan(sizes[0].height));
    });

    test('unir exige al menos dos PDFs', () async {
      expect(engine.merge([await _pdf(1)]), throwsA(isA<ValidationException>()));
    });

    test('unir un PDF cifrado usa su contraseña', () async {
      final locked = await _pdf(1, options: const PdfExportOptions(password: 'x'));
      final open = await _pdf(2);
      expect(engine.merge([locked, open]), throwsA(isA<PdfPasswordException>()));
      final merged = await engine.merge([locked, open], passwords: ['x', null]);
      expect(await PdfiumToolkit.pageCount(merged), 3);
    });

    test('dividir/extraer y reordenar páginas', () async {
      final source = await engine.merge([
        await engine.imagesToPdf([jpeg(600, 800)], const PdfExportOptions()),
        await engine.imagesToPdf([jpeg(1000, 500)], const PdfExportOptions()),
        await engine.imagesToPdf([jpeg(600, 800)], const PdfExportOptions()),
      ]);
      final extracted = await engine.extractPages(source, [1]);
      // La página copiada conserva su imagen (no es una hoja en blanco).
      expect(extracted.length, greaterThan(source.length ~/ 5));
      final one = await _sizes(extracted);
      expect(one, hasLength(1));
      expect(one[0].width, greaterThan(one[0].height));

      final reordered = await engine.extractPages(source, [2, 1, 0]);
      final r = await _sizes(reordered);
      expect(r, hasLength(3));
      expect(r[1].width, greaterThan(r[1].height));

      expect(engine.extractPages(source, [7]), throwsA(isA<ValidationException>()));
    });

    test('parsePageRanges interpreta intervalos y valida límites', () {
      expect(PdfToolkit.parsePageRanges('1-3, 5', 6), [0, 1, 2, 4]);
      expect(PdfToolkit.parsePageRanges('4-2', 6), [3, 2, 1]);
      expect(PdfToolkit.parsePageRanges(' 2 ;6 ', 6), [1, 5]);
      expect(() => PdfToolkit.parsePageRanges('', 6), throwsA(isA<ValidationException>()));
      expect(() => PdfToolkit.parsePageRanges('1-9', 6), throwsA(isA<ValidationException>()));
      expect(() => PdfToolkit.parsePageRanges('a-b', 6), throwsA(isA<ValidationException>()));
    });

    test('proteger un PDF existente', () async {
      final protected = await engine.protect(await _pdf(2), password: 'clave');
      expect(await PdfiumToolkit.isEncrypted(protected), isTrue);
      expect(await PdfiumToolkit.pageCount(protected, password: 'clave'), 2);
      expect(engine.protect(await _pdf(1), password: ''), throwsA(isA<ValidationException>()));
    });

    test('estampar una firma PNG añade la imagen sin cambiar las páginas', () async {
      final source = await _pdf(2);
      final sig = img.Image(width: 300, height: 100, numChannels: 4);
      img.fillRect(sig, x1: 20, y1: 40, x2: 280, y2: 60, color: img.ColorRgba8(20, 40, 200, 255));
      final signed = await engine.stampImage(source, img.encodePng(sig), pageIndex: 1);
      expect(await PdfiumToolkit.pageCount(signed), 2);
      expect(signed.length, greaterThan(source.length));
      expect(engine.stampImage(source, img.encodePng(sig), pageIndex: 5), throwsA(isA<ValidationException>()));
    });

    test('un archivo que no es PDF da un error legible', () async {
      expect(engine.pageCount(Uint8List.fromList('hola'.codeUnits)), throwsA(isA<PdfProcessingException>()));
    });
  });

  group('Peso objetivo (MB)', () {
    test('firstStepUnder busca en binario el escalón más nítido que cabe', () async {
      final sizes = [900, 700, 520, 410, 300, 250, 180];
      final probed = <int>[];
      Future<int> sizeOf(int i) async {
        probed.add(i);
        return sizes[i];
      }

      expect(await PdfToolkit.firstStepUnder(sizes.length, 420, sizeOf), 3);
      expect(probed.length, lessThanOrEqualTo(3), reason: 'búsqueda binaria, no lineal');
      expect(await PdfToolkit.firstStepUnder(sizes.length, 1000, sizeOf), 0);
      expect(await PdfToolkit.firstStepUnder(sizes.length, 10, sizeOf), sizes.length - 1, reason: 'el más liviano');
    });

    test('exportar con peso objetivo queda por debajo del límite', () async {
      final images = [jpeg(2400, 3200), jpeg(2400, 3200)];
      final full = await engine.imagesToPdf(images, const PdfExportOptions());
      const target = 400 * 1024;
      expect(full.length, greaterThan(target), reason: 'el caso de prueba debe exceder el objetivo');

      final fitted = await engine.imagesToPdf(images, const PdfExportOptions(targetSizeBytes: target));
      expect(fitted.length, lessThanOrEqualTo(target));
      expect(await PdfiumToolkit.pageCount(fitted), 2);

      // Con más margen usa un escalón más nítido (más pesado).
      final roomy = await engine.imagesToPdf(images, PdfExportOptions(targetSizeBytes: full.length));
      expect(roomy.length, greaterThan(fitted.length));
      expect(roomy.length, lessThanOrEqualTo(full.length));
    });

    test('peso objetivo + contraseña: cifrado y dentro del límite', () async {
      const target = 500 * 1024;
      final bytes = await engine.imagesToPdf(
        [jpeg(2400, 3200)],
        const PdfExportOptions(targetSizeBytes: target, password: 'clave'),
      );
      expect(bytes.length, lessThanOrEqualTo(target));
      expect(await engine.isEncrypted(bytes), isTrue);
    });

    test('comprimir un PDF existente a un peso concreto', () async {
      final source = await PdfEngineService().imagesToPdf([jpeg(2400, 3200), jpeg(2400, 3200)], const PdfExportOptions());
      const target = 250 * 1024;
      final result = await PdfEngineService(rasterizer: _NoisyRasterizer())
          .compressToTarget(source, targetBytes: target);
      expect(result.compressedSize, lessThanOrEqualTo(target));
      expect(result.rasterized, isTrue);
      expect(await PdfiumToolkit.pageCount(result.bytes), 2);
      // Conserva el tamaño de hoja.
      final before = (await _sizes(source))[0];
      final after = (await _sizes(result.bytes))[0];
      expect(after.width, closeTo(before.width, 1));
    });

    test('si ya pesa menos que el objetivo se devuelve tal cual', () async {
      final source = await _pdf(1);
      final result = await PdfEngineService(rasterizer: _NoisyRasterizer())
          .compressToTarget(source, targetBytes: source.length + 1);
      expect(identical(result.bytes, source), isTrue);
      expect(result.improved, isFalse);
    });
  });

  group('Compresión', () {
    test('sin rasterizador nunca empeora el tamaño', () async {
      final source = await _pdf(2);
      final result = await engine.compress(source, level: PdfQuality.low);
      expect(result.compressedSize, lessThanOrEqualTo(source.length));
      expect(result.rasterized, isFalse);
      expect(await PdfiumToolkit.pageCount(result.bytes), 2);
    });

    test('con rasterizador recomprime las páginas e informa del ahorro', () async {
      final source = await PdfEngineService().imagesToPdf([jpeg(2400, 3200), jpeg(2400, 3200)], const PdfExportOptions());
      final result = await PdfEngineService(rasterizer: _FakeRasterizer()).compress(source, level: PdfQuality.low);
      expect(result.rasterized, isTrue);
      expect(result.improved, isTrue);
      expect(result.savedRatio, greaterThan(0.5));
      expect(result.originalSize, source.length);
      expect(await PdfiumToolkit.pageCount(result.bytes), 2);
      // Conserva el tamaño de hoja original.
      final before = (await _sizes(source))[0];
      final after = (await _sizes(result.bytes))[0];
      expect(after.width, closeTo(before.width, 1));
      expect(after.height, closeTo(before.height, 1));
    });
  });
  group('PDF buscable (capa OCR invisible)', () {
    test('las páginas con OCR llevan texto seleccionable; las demás no', () async {
      final bytes = await engine.imagesToPdf(
        [jpeg(600, 800), jpeg(600, 800)],
        const PdfExportOptions(pageSize: PdfPageSize.a4),
        texts: ['Contrato de arrendamiento\nCláusula PRIMERA: renta mensual', null],
      );
      final first = await _text(bytes, page: 0);
      expect(first, contains('Contrato de arrendamiento'));
      expect(first, contains('Cláusula PRIMERA'));
      expect((await _text(bytes, page: 1)).trim(), isEmpty);
    });

    test('buildDocumentPdf usa el ocrText guardado en cada página', () async {
      final env = await TestEnv.create();
      final page = await env.makePage('doc1', 'p1', ocr: 'Factura 0042 total 1.234,56');
      final doc = env.makeDocument('doc1', pages: [page]);
      final bytes = await engine.buildDocumentPdf(doc, const PdfExportOptions());
      expect(await _text(bytes), contains('Factura 0042'));
    });

    test('la capa es invisible: no cambia el render de la página', () async {
      final image = jpeg(600, 800);
      final plain = await engine.imagesToPdf([image], const PdfExportOptions());
      final withText = await engine.imagesToPdf([image], const PdfExportOptions(), texts: ['Hola mundo']);
      expect(String.fromCharCodes(withText.take(5)), '%PDF-');
      expect(withText.length, greaterThan(plain.length));
      expect(await _text(withText), contains('Hola mundo'));
      // Modo de render 3 (invisible): el render es idéntico al de la página sin texto.
      final a = await _render(plain), b = await _render(withText);
      expect(b, a);
    });

    test('caracteres fuera de Latin-1 no rompen la exportación', () {
      expect(PdfToolkit.pdfSafeText('“Hola” — 5 € • ✓ 日本'), '"Hola" - 5 EUR -     ');
    });

    test('con contraseña sigue siendo buscable tras abrirlo', () async {
      final bytes = await engine.imagesToPdf(
        [jpeg(600, 800)],
        const PdfExportOptions(password: 'clave1'),
        texts: ['Documento confidencial'],
      );
      expect(await _text(bytes, password: 'clave1'), contains('Documento confidencial'));
    });
  });
}
