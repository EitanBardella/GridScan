import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:gridscan/data/services/pdf_engine_service.dart';
import 'package:gridscan/data/services/pdf_security.dart';
import 'package:gridscan/data/services/pdf_toolkit.dart';
import 'package:gridscan/data/services/pdfium_toolkit.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdf;
import 'package:pdf/widgets.dart' as pw;

import '../helpers/test_env.dart';

/// PDF vectorial con una línea de texto por página.
Future<Uint8List> _textPdf(List<String> pages, {String? password}) {
  final doc = pw.Document();
  if (password != null) {
    doc.document.encryption = PdfAes256Encryption(doc.document, userPassword: password);
  }
  for (final text in pages) {
    doc.addPage(pw.Page(pageFormat: pdf.PdfPageFormat.a4, build: (_) => pw.Text(text)));
  }
  return doc.save();
}

void main() {
  final engine = PdfEngineService();

  group('Sin licencias comerciales', () {
    test('pubspec y código no dependen de Syncfusion', () async {
      final pubspec = await File('pubspec.yaml').readAsString();
      expect(pubspec.toLowerCase(), isNot(contains('syncfusion')));
      expect(pubspec, contains('pdfrx'));
      final sources = Directory('lib').list(recursive: true).where((e) => e is File && e.path.endsWith('.dart'));
      await for (final file in sources) {
        expect((await (file as File).readAsString()).toLowerCase(), isNot(contains('syncfusion')), reason: file.path);
      }
    });
  });

  group('Lectura con PDFium (pdfrx)', () {
    test('cuenta páginas y extrae el texto nativo de cada una', () async {
      final bytes = await _textPdf(['Primera hoja del contrato', 'Segunda hoja']);
      expect(await engine.pageCount(bytes), 2);
      final texts = await engine.pageTexts(bytes);
      expect(texts[0], contains('Primera hoja del contrato'));
      expect(texts[1], contains('Segunda hoja'));
      expect(await engine.pageTexts(bytes, pages: [1]), [texts[1]]);
    });

    test('una página escaneada (solo imagen) no tiene texto', () async {
      final bytes = await PdfToolkit.imagesToPdf([jpeg(300, 400)]);
      expect((await engine.pageTexts(bytes)).single.trim(), isEmpty);
    });

    test('contraseña ausente o incorrecta da errores legibles', () async {
      final locked = await _textPdf(['Secreto'], password: 'clave');
      await expectLater(
        engine.pageCount(locked),
        throwsA(isA<PdfPasswordException>().having((e) => e.message, 'message', contains('protegido'))),
      );
      await expectLater(
        engine.pageCount(locked, password: 'otra'),
        throwsA(isA<PdfPasswordException>().having((e) => e.message, 'message', contains('no es correcta'))),
      );
      expect(await engine.pageTexts(locked, password: 'clave'), [contains('Secreto')]);
    });

    test('descifrar produce una copia sin contraseña con el mismo texto', () async {
      final locked = await _textPdf(['Uno', 'Dos'], password: 'x');
      final plain = await engine.decrypt(locked, password: 'x');
      expect(await engine.isEncrypted(plain), isFalse);
      expect(await engine.pageTexts(plain), [contains('Uno'), contains('Dos')]);
    });

    test('dividir conserva el texto vectorial (no rasteriza)', () async {
      final source = await _textPdf(['A1', 'B2', 'C3']);
      final out = await engine.extractPages(source, [2, 0]);
      expect(await engine.pageTexts(out), [contains('C3'), contains('A1')]);
    });
  });

  group('Cifrado AES-256 propio (R6)', () {
    test('los permisos se codifican en /P', () {
      const none = PdfPermissionSet(print: false);
      const all = PdfPermissionSet(print: true, copy: true, edit: true);
      expect(none.flags & (1 << 2), 0);
      expect(all.flags & (1 << 2), isNot(0));
      expect(all.flags & (1 << 4), isNot(0));
      expect(const PdfPermissionSet().flags & (1 << 4), 0, reason: 'copiar restringido por defecto');
      expect(none.flags, isNegative, reason: 'bits altos reservados a 1');
    });

    test('el hash 2.B es determinista y depende de la sal', () {
      final pwd = Uint8List.fromList('clave'.codeUnits);
      final a = PdfAes256Encryption.hash(pwd, Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]));
      final b = PdfAes256Encryption.hash(pwd, Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8]));
      final c = PdfAes256Encryption.hash(pwd, Uint8List.fromList([8, 7, 6, 5, 4, 3, 2, 1]));
      expect(a, hasLength(32));
      expect(a, b);
      expect(a, isNot(c));
    });

    test('proteger un PDF existente: cifrado, mismo tamaño de hoja y texto buscable', () async {
      final source = await _textPdf(['Informe trimestral confidencial', 'Anexo']);
      final protected = await engine.protect(source, password: 'clave', dpi: 72);
      expect(await engine.isEncrypted(protected), isTrue);
      expect(await engine.pageCount(protected, password: 'clave'), 2);
      final before = await engine.pageSizes(source);
      final after = await engine.pageSizes(protected, password: 'clave');
      expect(after[0].width, closeTo(before[0].width, 1));
      expect(after[0].height, closeTo(before[0].height, 1));
      expect((await engine.pageTexts(protected, password: 'clave')).first, contains('Informe trimestral'));
    });

    test('re-proteger un PDF cifrado usa su contraseña actual', () async {
      final locked = await _textPdf(['Hola'], password: 'vieja');
      await expectLater(engine.protect(locked, password: 'nueva'), throwsA(isA<PdfPasswordException>()));
      final relocked = await engine.protect(locked, password: 'nueva', currentPassword: 'vieja', dpi: 72);
      await expectLater(engine.pageCount(relocked, password: 'vieja'), throwsA(isA<PdfPasswordException>()));
      expect(await engine.pageCount(relocked, password: 'nueva'), 1);
    });
  });

  test('la firma queda estampada en la posición indicada y el texto sigue intacto', () async {
    final source = await _textPdf(['Contrato de servicios']);
    final sig = img.Image(width: 200, height: 100, numChannels: 4);
    img.fill(sig, color: img.ColorRgba8(20, 40, 200, 255));
    const placement = StampPlacement(left: 0.5, top: 0.5, width: 0.4);
    final signed = await engine.stampImage(source, img.encodePng(sig), pageIndex: 0, placement: placement);
    expect((await engine.pageTexts(signed)).single, contains('Contrato de servicios'));

    final page = await PdfiumToolkit.use(signed, (doc) => PdfiumToolkit.renderPage(doc, 0, dpi: 72));
    // Centro de la firma: x = 0.5 + 0.2, y = 0.5 + (0.4 · ancho / 2) / alto.
    final cx = (page.width * 0.7).round();
    final cy = (page.height * 0.5 + page.width * 0.4 * 0.25).round();
    final inside = page.getPixel(cx, cy);
    expect([inside.r, inside.g, inside.b], [20, 40, 200]);
    final outside = page.getPixel((page.width * 0.25).round(), (page.height * 0.75).round());
    expect([outside.r, outside.g, outside.b], [255, 255, 255]);
  });

  test('el rasterizador de PDFium entrega un PNG por página', () async {
    final bytes = await _textPdf(['a', 'b']);
    final pngs = await const PdfiumRasterizer().rasterize(bytes, dpi: 36).toList();
    expect(pngs, hasLength(2));
    final first = img.decodePng(pngs.first)!;
    expect(first.width, closeTo(595 / 2, 2));
    final only = await const PdfiumRasterizer().rasterize(bytes, dpi: 36, pages: [1]).toList();
    expect(only, hasLength(1));
  });
}
