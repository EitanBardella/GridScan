import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/data/services/ocr_engine_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gridscan/data/services/pdf_toolkit.dart';
import 'package:gridscan/data/services/settings_store.dart';
import 'package:gridscan/presentation/providers/settings_provider.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/providers/scan_session_provider.dart';
import 'package:gridscan/presentation/screens/document_detail_screen.dart';
import 'package:gridscan/presentation/screens/page_editor_screen.dart';
import 'package:gridscan/presentation/screens/signature_screen.dart';
import 'package:gridscan/presentation/widgets/ocr_sheet.dart';
import 'package:gridscan/presentation/widgets/pdf_export_sheet.dart';
import 'package:gridscan/presentation/widgets/signature_pad.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';

class _FakeRecognizer implements TextRecognizerPort {
  @override
  Future<String> recognize(String imagePath) async => 'Contrato de servicios\nCláusula primera';

  @override
  Future<void> close() async {}
}

void main() {
  group('SignatureController', () {
    testWidgets('exporta un PNG transparente recortado al trazo', (tester) async {
      final c = SignatureController(color: signatureInks[1].$2);
      expect(c.isEmpty, isTrue);
      c
        ..begin(const Offset(10, 10))
        ..extend(const Offset(60, 30))
        ..extend(const Offset(110, 12));
      expect(c.isEmpty, isFalse);

      final png = await tester.runAsync(() => c.toPng(pixelRatio: 2));
      final image = img.decodePng(png!)!;
      expect(image.numChannels, 4);
      // Contorno ≈ (100 + 2·(3.2+8)) × (20 + 2·(3.2+8)) lógicos, a 2×.
      expect(image.width, inInclusiveRange(240, 250));
      expect(image.height, inInclusiveRange(80, 90));
      expect(image.getPixel(0, 0).a, 0, reason: 'fondo transparente');
      final hasBlueInk = image.any((p) => p.a > 200 && p.b > 150 && p.r < 80);
      expect(hasBlueInk, isTrue);

      // Cambiar la tinta recolorea toda la firma; deshacer y limpiar.
      c.color = signatureInks[2].$2;
      expect(c.strokes.single.color, signatureInks[2].$2);
      c.undo();
      expect(c.isEmpty, isTrue);
      expect(await tester.runAsync(() => c.toPng()), isNull);
    });

    testWidgets('el lienzo captura trazos con el dedo', (tester) async {
      AppHarness.phoneViewport(tester);
      final c = SignatureController();
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SignaturePad(controller: c))));
      await tester.drag(find.byType(SignaturePad), const Offset(120, 40));
      expect(c.isEmpty, isFalse);
      expect(c.strokes.single.points.length, greaterThan(1));
    });
  });

  group('Detalle', () {
    late AppHarness h;
    setUp(() async => h = await AppHarness.create(
          overrides: [ocrEngineProvider.overrideWithValue(OcrEngineService(recognizer: _FakeRecognizer()))],
        ));

    Future<DocumentProject> contrato(WidgetTester tester) async {
      final docs = (await tester.runAsync(() => h.container.read(documentsProvider(allDocumentsQuery).future)))!;
      final d = docs.firstWhere((d) => d.title.startsWith('Contrato'));
      await tester.runAsync(() => h.container.read(documentProvider(d.id).future));
      return d;
    }

    testWidgets('OCR: reconoce la página, la guarda y ofrece copiar / TXT / re-escanear', (tester) async {
      AppHarness.phoneViewport(tester);
      final d = await contrato(tester);
      expect(d.pages.first.ocrText, isNull, reason: 'la página seleccionada aún no tiene OCR');
      await tester.pumpWidget(h.app(PageEditorScreen(documentId: d.id, initialPageId: d.pages.first.id)));
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('OCR'));
      await tester.pump();
      expect(find.byType(OcrSheet), findsOneWidget);
      expect(find.text('Texto reconocido'), findsOneWidget);

      // Deja correr el OCR (E/S real) y el refresco del documento.
      DocumentProject? latest;
      for (var i = 0; i < 30 && latest?.pages.first.ocrText == null; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        // Sin `runAsync` aquí: el provider se recarga dentro del FakeAsync.
        latest = h.container.read(documentProvider(d.id)).value;
      }
      await tester.pump();
      expect(latest!.pages.first.ocrText, 'Contrato de servicios\nCláusula primera');
      expect(find.textContaining('Cláusula primera'), findsOneWidget);
      expect(find.textContaining('Copiar'), findsOneWidget);
      expect(find.textContaining('Releer'), findsOneWidget);
      expect(find.textContaining('TXT'), findsOneWidget);
    });

    testWidgets('Exportar PDF abre las opciones de hoja, calidad y contraseña', (tester) async {
      AppHarness.phoneViewport(tester);
      final d = await contrato(tester);
      await tester.pumpWidget(h.app(DocumentDetailScreen(documentId: d.id)));
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Exportar PDF'));
      await tester.pumpAndSettle();
      for (final label in [...PdfPageSize.values.map((v) => v.label), ...PdfQuality.values.map((v) => v.label)]) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Contraseña de apertura'), findsOneWidget);

      // Activar contraseña exige un mínimo de 4 caracteres.
      await tester.tap(find.byType(Switch).last); // contraseña
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'abc');
      await tester.tap(find.widgetWithText(FilledButton, 'Exportar PDF'));
      await tester.pump();
      expect(find.text('Usa al menos 4 caracteres'), findsOneWidget);
    });
  });

  testWidgets('Hoja de exportación devuelve las opciones elegidas', (tester) async {
    AppHarness.phoneViewport(tester);
    PdfExportOptions? result;
    await tester.pumpWidget(ProviderScope(child: MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showPdfExportOptionsSheet(context, title: 'Doc', pageCount: 2),
          child: const Text('abrir'),
        ),
      ),
    )));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A4'));
    await tester.tap(find.text('Baja'));
    await tester.tap(find.byType(Switch).last); // contraseña
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'clave123');
    await tester.tap(find.widgetWithText(FilledButton, 'Exportar PDF'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.pageSize, PdfPageSize.a4);
    expect(result!.quality, PdfQuality.low);
    expect(result!.password, 'clave123');
  });

  testWidgets('peso objetivo: oculta la calidad y devuelve los bytes elegidos', (tester) async {
    AppHarness.phoneViewport(tester);
    PdfExportOptions? result;
    await tester.pumpWidget(ProviderScope(child: MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showPdfExportOptionsSheet(context, title: 'Doc', pageCount: 2),
          child: const Text('abrir'),
        ),
      ),
    )));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamaño máximo objetivo'));
    await tester.pumpAndSettle();
    expect(find.text('Media'), findsNothing, reason: 'el peso sustituye a los niveles');
    expect(find.byType(Slider), findsOneWidget);
    await tester.tap(find.text('2 MB'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Exportar PDF'));
    await tester.pumpAndSettle();
    expect(result!.targetSizeBytes, 2 * 1024 * 1024);
  });

  testWidgets('la hoja de exportación arranca con el tamaño de Ajustes', (tester) async {
    AppHarness.phoneViewport(tester);
    final container = ProviderContainer(
      overrides: [settingsStoreProvider.overrideWithValue(InMemorySettingsStore())],
    );
    addTearDown(container.dispose);
    await container.read(settingsProvider.notifier).update((s) => s.copyWith(defaultPageSize: PdfPageSize.letter));

    PdfExportOptions? result;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showPdfExportOptionsSheet(context, title: 'Doc', pageCount: 1),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    final carta = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Carta'));
    expect(carta.selected, isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Exportar PDF'));
    await tester.pumpAndSettle();
    expect(result!.pageSize, PdfPageSize.letter);
  });
}
