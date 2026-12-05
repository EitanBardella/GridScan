import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:gridscan/data/repositories/document_repository_impl.dart';
import 'package:gridscan/data/services/image_filter_service.dart';
import 'package:gridscan/data/services/image_pipeline.dart';
import 'package:gridscan/data/services/ocr_engine_service.dart';
import 'package:gridscan/data/services/pdfium_toolkit.dart';
import 'package:gridscan/data/services/processing_service.dart';
import 'package:gridscan/data/services/scanner_engine_service.dart';
import 'package:gridscan/data/services/signature_store.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:image/image.dart' as img;

import '../helpers/test_env.dart';

class _FakeRecognizer implements TextRecognizerPort {
  _FakeRecognizer(this.text);
  final String text;
  final List<String> calls = [];

  @override
  Future<String> recognize(String imagePath) async {
    calls.add(imagePath);
    return text;
  }

  @override
  Future<void> close() async {}
}

/// Firma sintética: trazo azul opaco sobre fondo transparente.
Uint8List signaturePng({int width = 300, int height = 100}) {
  final sig = img.Image(width: width, height: height, numChannels: 4);
  img.fillRect(sig, x1: 0, y1: height ~/ 3, x2: width - 1, y2: 2 * height ~/ 3, color: img.ColorRgba8(20, 40, 220, 255));
  return img.encodePng(sig);
}

/// Imagen blanca lisa.
Uint8List whiteJpeg(int w, int h) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  return img.encodeJpg(image, quality: 95);
}

void main() {
  group('OcrEngineService', () {
    test('sin motor nativo lanza OcrException legible', () async {
      final env = await TestEnv.create();
      final page = await env.makePage('doc1', 'p1');
      expect(OcrEngineService().isAvailable, isFalse);
      expect(OcrEngineService().recognizePage(page), throwsA(isA<OcrException>()));
    });

    test('reconoce la imagen mostrada y normaliza el texto', () async {
      final env = await TestEnv.create();
      final page = await env.makePage('doc1', 'p1');
      final fake = _FakeRecognizer('  Factura  \r\nTotal: 42 €\n\n\n\nGracias   ');
      final out = await OcrEngineService(recognizer: fake).recognizePage(page);
      expect(fake.calls, [page.displayImagePath]);
      expect(out.ocrText, 'Factura\nTotal: 42 €\n\nGracias');
      expect(out.hasOcr, isTrue);
    });

    test('joinPages separa por página y omite las vacías', () {
      final now = DateTime(2026);
      ScannedPage pg(int i, String? t) =>
          ScannedPage(id: 'p$i', documentId: 'd', order: i, originalImagePath: 'x', createdAt: now, ocrText: t);
      expect(OcrEngineService.joinPages([pg(0, 'Solo')]), 'Solo');
      expect(
        OcrEngineService.joinPages([pg(0, 'Uno'), pg(1, ''), pg(2, 'Tres')]),
        '— Página 1 —\nUno\n\n— Página 3 —\nTres',
      );
    });

    test('el texto reconocido se guarda y el buscador lo encuentra', () async {
      final env = await TestEnv.create();
      final repo = DocumentRepositoryImpl(database: env.database, storage: env.storage);
      final page = await env.makePage('doc1', 'p1');
      await repo.saveDocument(env.makeDocument('doc1', title: 'Escaneo', pages: [page]));

      final ocr = OcrEngineService(recognizer: _FakeRecognizer('Contrato de arrendamiento'));
      final recognized = await ocr.recognizePage(page);
      expect((await repo.updatePage(recognized)).isSuccess, isTrue);

      final found = (await repo.searchDocuments('arrendamiento')).valueOrNull!;
      expect(found.map((d) => d.id), ['doc1']);
      final stored = (await repo.getDocumentById('doc1')).valueOrNull!;
      expect(stored.pages.single.ocrText, 'Contrato de arrendamiento');
    });
  });

  group('Firma', () {
    test('stampSignature compone la tinta y respeta la transparencia', () {
      final base = img.Image(width: 1000, height: 1000);
      img.fill(base, color: img.ColorRgb8(255, 255, 255));
      final out = ImagePipeline.stampSignature(base, signaturePng(), left: 0.5, top: 0.5, width: 0.3);
      // Firma de 300×100 escalada a 300×100 px en (500, 500): trazo en y≈550.
      final inkPx = out.getPixel(650, 550);
      expect(inkPx.b, greaterThan(200));
      expect(inkPx.r, lessThan(60));
      // Zona transparente de la firma: el papel sigue blanco.
      final clear = out.getPixel(650, 505);
      expect([clear.r, clear.g, clear.b], everyElement(greaterThan(245)));
      // Fuera de la firma, intacto.
      expect(out.getPixel(100, 100).r, 255);
    });

    test('ImageFilterService.stampSignature: la firma sobrevive a un cambio de filtro', () async {
      final env = await TestEnv.create();
      final original = await env.storage.saveOriginalImage(documentId: 'doc1', pageId: 'p1', bytes: whiteJpeg(800, 1000));
      final page = ScannedPage(
        id: 'p1',
        documentId: 'doc1',
        order: 0,
        originalImagePath: original,
        filter: ScanFilterType.enhanced,
        createdAt: DateTime(2026),
      );
      final filters = ImageFilterService(storage: env.storage);
      final signed = await filters.stampSignature(page, signaturePng(), left: 0.1, top: 0.1, width: 0.5);

      expect(signed.croppedImagePath, isNotNull);
      expect(signed.processedImagePath, isNotNull);
      expect(signed.rotationQuarterTurns, 0);
      expect(File(signed.thumbnailPath!).existsSync(), isTrue);
      expect(File(original).existsSync(), isTrue, reason: 'el original no se toca');

      // Píxel dentro del trazo: (0.1 + 0.25)·800 = 280, (0.1·1000) + 0.5·800/3·0.5 ≈ 167.
      int blueAt(String path) => ImagePipeline.decode(File(path).readAsBytesSync()).getPixel(280, 167).b.toInt();
      int redAt(String path) => ImagePipeline.decode(File(path).readAsBytesSync()).getPixel(280, 167).r.toInt();
      expect(redAt(signed.processedImagePath!), lessThan(100));
      expect(blueAt(signed.processedImagePath!), greaterThan(150));

      // Cambiar a blanco y negro re-renderiza desde la fuente firmada.
      final bw = await filters.render(signed, filter: ScanFilterType.blackAndWhite);
      expect(redAt(bw.processedImagePath!), lessThan(100), reason: 'la firma sigue presente');
    });

    test('firma con filtro Original y página rotada', () async {
      final env = await TestEnv.create();
      final original = await env.storage.saveOriginalImage(documentId: 'doc1', pageId: 'p1', bytes: whiteJpeg(600, 300));
      final page = ScannedPage(
        id: 'p1',
        documentId: 'doc1',
        order: 0,
        originalImagePath: original,
        filter: ScanFilterType.original,
        rotationQuarterTurns: 1,
        createdAt: DateTime(2026),
      );
      final signed = await ImageFilterService(storage: env.storage)
          .stampSignature(page, signaturePng(), left: 0, top: 0, width: 1);
      expect(signed.processedImagePath, isNull);
      // La fuente firmada ya está girada: 300×600.
      final source = ImagePipeline.decode(File(signed.displayImagePath).readAsBytesSync());
      expect((source.width, source.height), (300, 600));
    });

    test('SignatureStore guarda, lista (recientes primero) y limita', () async {
      final env = await TestEnv.create();
      var t = DateTime(2026, 1, 1);
      final store = SignatureStore(storage: env.storage, clock: () => t = t.add(const Duration(seconds: 1)));
      for (var i = 0; i < SignatureStore.maxSaved + 2; i++) {
        await store.save(signaturePng(width: 100 + i));
      }
      final list = await store.list();
      expect(list, hasLength(SignatureStore.maxSaved));
      expect(list.first.width, 100 + SignatureStore.maxSaved + 1, reason: 'la última guardada va primero');
      expect(list.first.aspectRatio, closeTo((107) / 100, 0.01));
      await store.delete(list.first);
      expect(await store.list(), hasLength(SignatureStore.maxSaved - 1));
    });
  });

  group('ProcessingService.exportPdf', () {
    test('guarda el PDF en la carpeta del documento y reemplaza el anterior', () async {
      final env = await TestEnv.create();
      final pages = [await env.makePage('doc1', 'p1'), await env.makePage('doc1', 'p2', order: 1)];
      final doc = env.makeDocument('doc1', title: 'Contrato: v2/final', pages: pages);
      final processing = ProcessingService(
        scanner: ScannerEngineService(),
        filters: ImageFilterService(storage: env.storage),
        storage: env.storage,
      );

      final first = await processing.exportPdf(doc, const PdfExportOptions());
      expect(File(first.path).existsSync(), isTrue);
      expect(first.fileName, 'Contrato v2 final.pdf');
      expect(await PdfiumToolkit.pageCount(first.bytes), 2);

      final second = await processing.exportPdf(
        doc.copyWith(pdfPath: first.path),
        const PdfExportOptions(quality: PdfQuality.low, password: 'abcd'),
      );
      expect(second.isProtected, isTrue);
      expect(File(second.path).existsSync(), isTrue);
      expect(File(first.path).existsSync(), isFalse, reason: 'el PDF anterior se borra');
      expect(await PdfiumToolkit.isEncrypted(second.bytes), isTrue);
    });
  });

  test('safeFileName limpia caracteres no válidos', () {
    expect(safeFileName('  a/b\\c:d*?  '), 'a b c d.pdf');
    expect(safeFileName('', extension: 'txt'), 'documento.txt');
  });
}
