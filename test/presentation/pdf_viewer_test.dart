import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/data/services/incoming_files_service.dart';
import 'package:gridscan/data/services/pdf_engine_service.dart';
import 'package:gridscan/data/services/pdf_toolkit.dart';
import 'package:gridscan/data/services/pdfium_toolkit.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/providers/scan_session_provider.dart';
import 'package:gridscan/presentation/screens/pdf_tools_flows.dart';
import 'package:gridscan/presentation/screens/pdf_viewer_screen.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/test_env.dart';

/// Rasterizador síncrono: una imagen gris por página pedida.
class _FakeRasterizer implements PdfRasterizer {
  _FakeRasterizer(this.pageCount);
  final int pageCount;
  final rendered = <int>[];
  static final _png = img.encodePng(img.fill(img.Image(width: 42, height: 60), color: img.ColorRgb8(220, 220, 220)));

  @override
  Stream<Uint8List> rasterize(Uint8List pdf, {required double dpi, List<int>? pages}) async* {
    for (final i in pages ?? [for (var i = 0; i < pageCount; i++) i]) {
      rendered.add(i);
      yield _png;
    }
  }
}

/// En los tests de widgets el lector no llama a PDFium (su isolate de fondo
/// no avanza dentro del reloj falso de `testWidgets`).
class _WidgetEngine extends PdfEngineService {
  _WidgetEngine({super.rasterizer});

  @override
  Future<List<({double width, double height})>> pageSizes(Uint8List pdf, {String? password}) async =>
      const [(width: 300.0, height: 400.0), (width: 300.0, height: 400.0), (width: 400.0, height: 300.0)];
}

void main() {
  late AppHarness h;
  late _FakeRasterizer rasterizer;
  late Uint8List pdfBytes;

  setUpAll(() async {
    await PdfiumToolkit.ensureInitialized();
    pdfBytes = await PdfToolkit.imagesToPdf([jpeg(300, 400), jpeg(300, 400), jpeg(400, 300)]);
  });

  setUp(() async {
    rasterizer = _FakeRasterizer(3);
    h = await AppHarness.create(
      seed: false,
      overrides: [pdfEngineProvider.overrideWithValue(_WidgetEngine(rasterizer: rasterizer))],
    );
  });

  PickedPdf picked() => PickedPdf(name: 'Contrato firmado.pdf', bytes: pdfBytes, pageCount: 3);

  group('PdfViewerScreen', () {
    testWidgets('lectura limpia: acciones en la barra superior y miniaturas en el panel', (tester) async {
      AppHarness.phoneViewport(tester);
      await tester.pumpWidget(h.app(PdfViewerScreen(pdf: picked(), renderBytes: pdfBytes)));
      await tester.pump();

      expect(find.text('Contrato firmado'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
      expect(find.bySemanticsLabel('Página 1 de 3'), findsOneWidget);
      expect(find.byTooltip('Compartir'), findsOneWidget);
      expect(find.byTooltip('Páginas'), findsOneWidget);
      // Sin barra inferior ni tira de miniaturas.
      expect(find.bySemanticsLabel('Ir a la página 3'), findsNothing);
      expect(find.text('Importar'), findsNothing);
      expect(rasterizer.rendered, contains(0), reason: 'renderiza la página visible');

      // Menú ⋮ con Firmar / Editar, Importar e Ir a página.
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      for (final label in ['Firmar / Editar', 'Importar a mi biblioteca', 'Ir a página']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      await tester.tapAt(const Offset(5, 400)); // cierra el menú
      await tester.pumpAndSettle();

      // Lectura vertical paginada por defecto: una página por vista.
      final pager = find.byType(PageView);
      expect(pager, findsOneWidget);
      expect(tester.widget<PageView>(pager).scrollDirection, Axis.vertical);
      expect(find.byTooltip('Lectura horizontal'), findsOneWidget);

      // La página ocupa el alto disponible, centrada, sin asomar la siguiente.
      final viewport = tester.getRect(pager);
      final first = tester.getRect(find.bySemanticsLabel('Página 1'));
      expect(viewport.intersect(first), first, reason: 'la página cabe entera en la vista');
      expect((first.center.dx - viewport.center.dx).abs(), lessThan(1));
      expect(find.bySemanticsLabel('Página 2'), findsNothing);

      // Un arrastre corto no cambia de página; uno largo salta exactamente una.
      await tester.drag(pager, const Offset(0, -60));
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget);
      await tester.fling(pager, const Offset(0, -350), 1500);
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(find.bySemanticsLabel('Página 1'), findsNothing);
      await tester.fling(pager, const Offset(0, -350), 1500);
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      // Al final no hay más páginas.
      await tester.fling(pager, const Offset(0, -350), 1500);
      await tester.pumpAndSettle();
      expect(find.text('3 / 3'), findsOneWidget);
      // Deslizar hacia abajo vuelve a la anterior.
      await tester.fling(pager, const Offset(0, 350), 1500);
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);

      // ☰ abre el panel con las miniaturas; tocar una cierra el panel y salta.
      await tester.tap(find.byTooltip('Páginas'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      expect(find.bySemanticsLabel('Ir a la página 1'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Ir a la página 1'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('1 / 3'), findsOneWidget);
    });

    testWidgets('alternar a lectura horizontal (diapositivas) y volver a vertical', (tester) async {
      AppHarness.phoneViewport(tester);
      await tester.pumpWidget(h.app(PdfViewerScreen(pdf: picked(), renderBytes: pdfBytes)));
      await tester.pump();

      await tester.tap(find.byTooltip('Lectura horizontal'));
      await tester.pumpAndSettle();
      expect(find.byType(PageView), findsOneWidget);
      expect(tester.widget<PageView>(find.byType(PageView)).scrollDirection, Axis.horizontal);
      expect(find.byTooltip('Lectura vertical'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);

      // Deslizar hacia la izquierda pasa a la página siguiente.
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);

      // El panel de miniaturas también funciona en horizontal.
      await tester.tap(find.byTooltip('Páginas'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Ir a la página 3'));
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.text('3 / 3'), findsOneWidget);

      // Volver a vertical conserva la página.
      await tester.tap(find.byTooltip('Lectura vertical'));
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(find.byType(PageView)).scrollDirection, Axis.vertical);
      expect(find.text('3 / 3'), findsOneWidget);
      expect(find.bySemanticsLabel('Página 3'), findsOneWidget);
    });

    testWidgets('el indicador permite saltar a una página concreta', (tester) async {
      AppHarness.phoneViewport(tester);
      await tester.pumpWidget(h.app(PdfViewerScreen(pdf: picked(), renderBytes: pdfBytes)));
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Página 1 de 3'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '2');
      await tester.tap(find.widgetWithText(FilledButton, 'Ir'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
    });

    testWidgets('doble toque amplía y bloquea el desplazamiento vertical', (tester) async {
      AppHarness.phoneViewport(tester);
      await tester.pumpWidget(h.app(PdfViewerScreen(pdf: picked(), renderBytes: pdfBytes)));
      await tester.pump();

      final page = find.bySemanticsLabel('Página 1');
      await tester.tap(page);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(page);
      await tester.pumpAndSettle();
      final view = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
      expect(view.transformationController!.value.getMaxScaleOnAxis(), greaterThan(2));
      expect(tester.widget<PageView>(find.byType(PageView)).physics, isA<NeverScrollableScrollPhysics>());

      final before = view.transformationController!.value.clone();
      await tester.fling(find.byType(PageView), const Offset(0, -600), 1500);
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget, reason: 'con zoom el gesto mueve la página, no salta a la siguiente');
      expect(view.transformationController!.value, isNot(before), reason: 'el arrastre desplaza la página ampliada');

      // Otro doble toque restaura y vuelve a permitir el desplazamiento.
      await tester.tap(page);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(page);
      await tester.pumpAndSettle();
      expect(tester.widget<PageView>(find.byType(PageView)).physics, isA<PageScrollPhysics>());
    });

    testWidgets('en horizontal el doble toque amplía y bloquea el cambio de página', (tester) async {
      AppHarness.phoneViewport(tester);
      await tester.pumpWidget(h.app(PdfViewerScreen(pdf: picked(), renderBytes: pdfBytes)));
      await tester.pump();
      await tester.tap(find.byTooltip('Lectura horizontal'));
      await tester.pumpAndSettle();

      final page = find.bySemanticsLabel('Página 1');
      await tester.tap(page);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(page);
      await tester.pumpAndSettle();
      final view = tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
      expect(view.transformationController!.value.getMaxScaleOnAxis(), greaterThan(2));
      expect(tester.widget<PageView>(find.byType(PageView)).physics, isA<NeverScrollableScrollPhysics>());

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.text('1 / 3'), findsOneWidget, reason: 'con zoom el gesto mueve la página, no cambia de hoja');
    });

    testWidgets('Firmar / Editar abre las herramientas sobre este PDF', (tester) async {
      AppHarness.phoneViewport(tester);
      await tester.pumpWidget(h.app(PdfViewerScreen(pdf: picked(), renderBytes: pdfBytes)));
      await tester.pump();

      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Firmar / Editar'));
      await tester.pumpAndSettle();
      for (final label in ['Firmar', 'Reordenar o eliminar páginas', 'Extraer páginas', 'Comprimir']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
    });
  });

  test('importar un PDF crea un documento editable con una página por hoja', () async {
    final engine = PdfEngineService(rasterizer: rasterizer);
    final jpegs = await engine.toJpegs(pdfBytes, dpi: 150, quality: 90);
    expect(jpegs, hasLength(3));
    final c = h.container;
    final id = expectSuccess(await c
        .read(captureSaverProvider)
        .save([for (final j in jpegs) CapturedFrame.memory(j, fromScanner: true)], title: 'Contrato firmado'));
    final doc = await c.read(documentProvider(id).future);
    expect(doc.title, 'Contrato firmado');
    expect(doc.pageCount, 3);
    for (final page in doc.pages) {
      expect(File(page.displayImagePath).existsSync(), isTrue);
    }
  });

  test('un PDF cifrado se descifra para mostrarlo', () async {
    final engine = PdfEngineService();
    final locked = await engine.protect(pdfBytes, password: 'clave');
    expect(await engine.isEncrypted(locked), isTrue);
    final plain = await engine.decrypt(locked, password: 'clave');
    expect(await engine.isEncrypted(plain), isFalse);
    expect(await engine.pageCount(plain), 3);
  });

  group('Archivos recibidos de otras apps', () {
    test('fromMap interpreta el mensaje del canal', () {
      final f = IncomingFile.fromMap({'path': '/cache/incoming/1_a.pdf', 'name': 'a.pdf', 'kind': 'pdf'})!;
      expect(f.kind, IncomingKind.pdf);
      expect(f.name, 'a.pdf');
      expect(IncomingFile.fromMap({'path': '/x.jpg', 'kind': 'image'})!.kind, IncomingKind.image);
      expect(IncomingFile.fromMap({'path': '/x.txt', 'kind': 'zip'})!.kind, IncomingKind.other);
      expect(IncomingFile.fromMap({'name': 'sin ruta'}), isNull);
      expect(IncomingFile.fromMap('basura'), isNull);
    });

    test('los intents que llegan con la app abierta se emiten por updates', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('gridscan/incoming_files');
      final source = MethodChannelIncomingFiles(channel);
      final received = Completer<List<IncomingFile>>();
      final sub = source.updates.listen(received.complete);
      addTearDown(sub.cancel);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(const MethodCall('onFiles', [
          {'path': '/c/1.jpg', 'name': '1.jpg', 'kind': 'image'},
          {'path': '/c/2.jpg', 'name': '2.jpg', 'kind': 'image'},
        ])),
        (_) {},
      );
      final files = await received.future;
      expect(files.map((f) => f.name), ['1.jpg', '2.jpg']);
      expect(files.every((f) => f.kind == IncomingKind.image), isTrue);
    });

    test('fuera de Android no hay archivos iniciales', () async {
      expect(await const NoIncomingFiles().initialFiles(), isEmpty);
      if (!Platform.isAndroid) {
        expect(await MethodChannelIncomingFiles().initialFiles(), isEmpty);
      }
    });
  });
}
