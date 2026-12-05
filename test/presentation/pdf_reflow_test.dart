import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:gridscan/data/datasources/local_database_service.dart';
import 'package:gridscan/data/repositories/pdf_highlight_repository.dart';
import 'package:gridscan/data/services/ocr_engine_service.dart';
import 'package:gridscan/data/services/pdf_engine_service.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:gridscan/presentation/providers/core_providers.dart';
import 'package:gridscan/presentation/providers/scan_session_provider.dart';
import 'package:gridscan/presentation/screens/pdf_tools_flows.dart';
import 'package:gridscan/presentation/screens/pdf_viewer_screen.dart';
import 'package:gridscan/presentation/widgets/pdf_reflow_view.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';

const _page1 = 'El arrendatario se compromete a pagar la renta\n'
    'mensual dentro de los primeros cinco días de cada\n'
    'mes en el domicilio del arrendador.';
const _page2 = 'Segunda página del contrato.';

/// Motor con texto y tamaños fijos (sin PDFium en los tests de widgets).
class _TextEngine extends PdfEngineService {
  _TextEngine(this.texts);
  final List<String> texts;
  static final _png = img.encodePng(img.fill(img.Image(width: 42, height: 60), color: img.ColorRgb8(230, 230, 230)));

  @override
  Future<List<String>> pageTexts(Uint8List pdf, {String? password, List<int>? pages}) async => texts;

  @override
  Future<List<({double width, double height})>> pageSizes(Uint8List pdf, {String? password}) async =>
      [for (final _ in texts) (width: 595.0, height: 842.0)];

  @override
  Future<Uint8List> renderPage(Uint8List pdf, int index, {double dpi = 110}) async => _png;
}

/// Subrayados en memoria.
class _MemoryHighlights extends PdfHighlightRepository {
  _MemoryHighlights() : super(database: LocalDatabaseService());
  final items = <PdfHighlight>[];
  var _seq = 0;

  @override
  Future<List<PdfHighlight>> forPdf(String pdfKey) async => [for (final h in items) if (h.pdfKey == pdfKey) h];

  @override
  Future<PdfHighlight> add({
    required String pdfKey,
    required String pdfName,
    required int pageIndex,
    required int start,
    required int end,
    required String text,
    String? note,
  }) async {
    if (end <= start) throw const ValidationException('vacío');
    final h = PdfHighlight(
      id: 'h${_seq++}',
      pdfKey: pdfKey,
      pdfName: pdfName,
      pageIndex: pageIndex,
      start: start,
      end: end,
      text: text,
      note: note,
      createdAt: DateTime(2026, 11, 27),
    );
    items.add(h);
    return h;
  }

  @override
  Future<void> updateNote(String id, String? note) async {
    final i = items.indexWhere((h) => h.id == id);
    items[i] = items[i].withNote(note);
  }

  @override
  Future<void> delete(String id) async => items.removeWhere((h) => h.id == id);
}

class _FakeRecognizer implements TextRecognizerPort {
  @override
  Future<String> recognize(String imagePath) async => 'Texto de la hoja escaneada';
  @override
  Future<void> close() async {}
}

void main() {
  late AppHarness h;
  late _MemoryHighlights highlights;
  final bytes = Uint8List.fromList(List.generate(64, (i) => i));

  setUp(() async {
    highlights = _MemoryHighlights();
    h = await AppHarness.create(
      seed: false,
      overrides: [
        pdfEngineProvider.overrideWithValue(_TextEngine([_page1, _page2, ''])),
        pdfHighlightRepositoryProvider.overrideWithValue(highlights),
        ocrEngineProvider.overrideWithValue(OcrEngineService(recognizer: _FakeRecognizer())),
      ],
    );
  });

  PickedPdf picked() => PickedPdf(name: 'Contrato.pdf', bytes: bytes, pageCount: 3);

  Future<void> openReflow(WidgetTester tester) async {
    AppHarness.phoneViewport(tester);
    await tester.pumpWidget(h.app(PdfViewerScreen(pdf: picked(), renderBytes: bytes)));
    await tester.pump();
    await tester.tap(find.byTooltip('Modo Lectura'));
    await tester.pumpAndSettle();
  }

  String reflowText(WidgetTester tester) =>
      tester.widget<SelectableText>(find.byType(SelectableText)).textSpan!.toPlainText();

  Future<void> select(WidgetTester tester, int start, int end) async {
    final state = tester.state<EditableTextState>(find.byType(EditableText));
    state.userUpdateTextEditingValue(
      state.textEditingValue.copyWith(selection: TextSelection(baseOffset: start, extentOffset: end)),
      SelectionChangedCause.longPress,
    );
    await tester.pump();
    state.showToolbar();
    await tester.pumpAndSettle();
  }

  testWidgets('el Modo Lectura adapta el texto al ancho, cambia la letra y pasa de página', (tester) async {
    await openReflow(tester);

    // Saltos de línea del PDF unidos en un solo párrafo (sin scroll horizontal).
    expect(
      reflowText(tester),
      'El arrendatario se compromete a pagar la renta mensual dentro de los primeros cinco días de cada '
      'mes en el domicilio del arrendador.',
    );
    expect(find.byType(ListView), findsNothing);
    expect(find.byTooltip('Lectura horizontal'), findsNothing, reason: 'no aplica en Modo Lectura');
    expect(find.byTooltip('Salir del Modo Lectura'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    // A+ / A-
    double fontSize() => tester.widget<SelectableText>(find.byType(SelectableText)).textSpan!.style!.fontSize!;
    expect(fontSize(), 18);
    await tester.tap(find.text('A+'));
    await tester.pump();
    await tester.tap(find.text('A+'));
    await tester.pump();
    expect(fontSize(), 22);
    await tester.tap(find.text('A-'));
    await tester.pump();
    expect(fontSize(), 20);

    // Página siguiente: actualiza el indicador X / N.
    await tester.tap(find.byTooltip('Página siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(reflowText(tester), _page2);

    // Página escaneada sin texto: ofrece OCR.
    await tester.tap(find.byTooltip('Página siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    await tester.tap(find.text('Extraer texto con OCR'));
    for (var i = 0; i < 40 && find.byType(SelectableText).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(reflowText(tester), 'Texto de la hoja escaneada');
    expect(find.text('Texto reconocido con OCR'), findsOneWidget);

    // Volver a la lectura normal conserva la página.
    await tester.tap(find.byTooltip('Salir del Modo Lectura'));
    await tester.pumpAndSettle();
    expect(tester.widget<PageView>(find.byType(PageView)).scrollDirection, Axis.vertical);
    expect(find.text('3 / 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Página 3'), findsOneWidget);
  });

  testWidgets('subrayar, subrayar con nota, quitar y exportar a Markdown', (tester) async {
    await openReflow(tester);
    final text = reflowText(tester);

    // Sin subrayados, exportar avisa.
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exportar subrayados (.md)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Aún no hay subrayados'), findsOneWidget);

    // Subrayar "El arrendatario".
    await select(tester, 0, 15);
    await tester.tap(find.text('Subrayar'));
    await tester.pumpAndSettle();
    expect(highlights.items.single.text, 'El arrendatario');
    expect(highlights.items.single.pageIndex, 0);
    expect(find.text('1 subrayado en esta página'), findsOneWidget);
    final spans = (tester.widget<SelectableText>(find.byType(SelectableText)).textSpan!.children!).cast<TextSpan>();
    expect(spans.first.text, 'El arrendatario');
    expect(spans.first.style?.backgroundColor, kHighlightColor);

    // Subrayar con nota.
    final start = text.indexOf('cinco días');
    await select(tester, start, start + 'cinco días'.length);
    if (find.text('Subrayar con nota').evaluate().isEmpty) {
      // Barra de Android: las acciones que no caben van al desbordamiento.
      await tester.tap(find.byType(IconButton).last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Subrayar con nota'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Plazo de pago');
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(highlights.items, hasLength(2));
    expect(highlights.items.last.note, 'Plazo de pago');
    expect(find.text('Nota: Plazo de pago'), findsOneWidget);

    // Exportar: comparte un .md con # Título y ## Página X.
    MethodCall? shared;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (call) async {
        shared = call;
        return 'dev.fluttercommunity.plus/share/unavailable';
      },
    );
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), null));
    await tester.tap(find.byTooltip('Más opciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exportar subrayados (.md)'));
    for (var i = 0; i < 40 && shared == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(shared, isNotNull);
    final args = (shared!.arguments as Map).cast<String, Object?>();
    final path = (args['paths']! as List).single as String;
    expect(path, endsWith('Contrato - subrayados.md'));
    expect((args['mimeTypes']! as List).single, 'text/markdown');
    final md = File(path).readAsStringSync();
    expect(md, startsWith('# Contrato\n'));
    expect(md, contains('## Página 1'));
    expect(md, contains('> El arrendatario'));
    expect(md, contains('> cinco días'));
    expect(md, contains('**Nota:** Plazo de pago'));

    // Quitar un subrayado.
    await tester.tap(find.byTooltip('Quitar subrayado').first);
    await tester.pumpAndSettle();
    expect(highlights.items, hasLength(1));
    expect(find.text('1 subrayado en esta página'), findsOneWidget);
  });

  test('highlightSpans relocaliza un subrayado si cambió su posición', () {
    final h = PdfHighlight(
      id: 'x', pdfKey: 'k', pdfName: 'n', pageIndex: 0, start: 0, end: 4, text: 'casa',
      createdAt: DateTime(2026),
    );
    final spans = highlightSpans('una casa grande', [h]);
    expect(spans.map((s) => s.text), ['una ', 'casa', ' grande']);
    expect(spans[1].style?.backgroundColor, kHighlightColor);
    expect(highlightSpans('sin coincidencias', [h]).single.text, 'sin coincidencias');
  });
}
