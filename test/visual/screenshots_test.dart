@Tags(['visual'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/providers/scan_session_provider.dart';
import 'package:gridscan/presentation/screens/camera_screen.dart';
import 'package:gridscan/presentation/screens/document_detail_screen.dart';
import 'package:gridscan/presentation/screens/folder_screen.dart';
import 'package:gridscan/presentation/screens/main_shell.dart';
import 'package:gridscan/presentation/widgets/app_bars.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';

/// Capturas de revisión visual frente a `design_refs/`.
///
/// Se omiten por defecto (ver `dart_test.yaml`). Para regenerarlas:
/// `flutter test test/visual --run-skipped --update-goldens`
/// Usan Segoe UI como sustituta de Inter, así que solo son válidas en Windows.
void main() {
  late AppHarness h;

  setUpAll(loadRealFonts);
  setUp(() async => h = await AppHarness.create());

  void viewport(WidgetTester tester, double height) {
    tester.view
      ..physicalSize = Size(1080, height * 3)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  Future<void> shot(
    WidgetTester tester,
    Widget home,
    String name, {
    double height = 1700,
  }) async {
    viewport(tester, height);
    // flutter_test pinta las sombras sin desenfoque por defecto.
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    debugPrint('[shot] $name: pump');
    await tester.pumpWidget(h.app(home));
    await tester.pump();
    debugPrint('[shot] $name: precache');
    await AppHarness.precacheImages(tester);
    debugPrint('[shot] $name: settle');
    await tester.pump(const Duration(milliseconds: 400));
    debugPrint('[shot] $name: golden');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  Future<String> docId(WidgetTester tester, String prefix) async {
    final all = await tester.runAsync(
      () => h.container.read(documentsProvider(allDocumentsQuery).future),
    );
    return all!.firstWhere((d) => d.title.startsWith(prefix)).id;
  }

  for (final tab in ShellTab.values) {
    testWidgets('pestaña ${tab.name}', (tester) async {
      await h.prefetch(tester);
      await shot(
        tester,
        MainShell(initialTab: tab),
        'tab_${tab.name}',
        height: tab == ShellTab.files ? 1500 : 1750,
      );
    });
  }

  testWidgets('carpeta', (tester) async {
    final id = await docId(tester, 'Contrato');
    final doc = await tester.runAsync(
      () => h.container.read(documentProvider(id).future),
    );
    await h.prefetch(tester, folderIds: [doc!.folderId!]);
    await shot(
      tester,
      FolderScreen(folderId: doc.folderId!),
      'folder',
      height: 900,
    );
  });

  testWidgets('detalle', (tester) async {
    final id = await docId(tester, 'Contrato');
    await tester.runAsync(() => h.container.read(documentProvider(id).future));
    await shot(
      tester,
      DocumentDetailScreen(documentId: id),
      'detail',
      height: 1000,
    );
  });

  for (final mode in [CaptureMode.document, CaptureMode.idCard]) {
    testWidgets('cámara ${mode.name}', (tester) async {
      await shot(
        tester,
        CameraScreen(initialMode: mode),
        'camera_${mode.name}',
        height: 780,
      );
    });
  }

  for (final layout in ['Cuadrícula de 2 columnas', 'Cuadrícula de 3 columnas']) {
    testWidgets('herramientas $layout', (tester) async {
      await h.prefetch(tester);
      viewport(tester, 1100);
      debugDisableShadows = false;
      addTearDown(() => debugDisableShadows = true);
      await tester.pumpWidget(h.app(const MainShell(initialTab: ShellTab.tools)));
      await tester.pump();
      await AppHarness.precacheImages(tester);
      await tester.tap(find.bySemanticsLabel(layout));
      await tester.pump(const Duration(milliseconds: 400));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/tools_${layout.endsWith('2 columnas') ? 'grid2' : 'grid3'}.png'),
      );
    });
  }
}
