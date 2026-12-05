import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/providers/folder_providers.dart';
import 'package:gridscan/presentation/screens/camera_screen.dart';
import 'package:gridscan/presentation/screens/document_detail_screen.dart';
import 'package:gridscan/presentation/screens/main_shell.dart';
import 'package:gridscan/presentation/widgets/app_bars.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';

/// Regresiones del crash `_dependents.isEmpty` visto en dispositivo:
/// crear una carpeta y volver del escáner al guardar.
void main() {
  late AppHarness h;

  setUpAll(loadRealFonts);
  setUp(() async => h = await AppHarness.create());

  /// Deja avanzar la E/S real (sqlite, archivos, isolates) y los frames.
  Future<void> settleIo(WidgetTester tester, {int rounds = 8}) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Bombea E/S real hasta que [done] se cumpla (máx. ~20 s). Evita esperas
  /// fijas, que no alcanzan con la suite en paralelo, y nunca espera un
  /// `provider.future` tras una invalidación (se cuelga en el reloj falso).
  Future<void> settleUntil(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 90 && !done(); i++) {
      await settleIo(tester, rounds: 1);
    }
    await tester.pumpAndSettle();
  }

  bool hasRootFolder(String name) =>
      h.container.read(foldersProvider(null)).value?.any((f) => f.name == name) ?? false;

  testWidgets('Archivos: crear carpeta cierra el diálogo sin errores', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(const MainShell(initialTab: ShellTab.files)));
    await tester.pump();

    await tester.tap(find.text('Nueva carpeta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Facturas 2026');
    await tester.tap(find.text('Crear'));
    // Cierre animado del diálogo + inserción en BD + refresco de listas.
    await settleUntil(tester, () => find.byType(AlertDialog).evaluate().isEmpty && hasRootFolder('Facturas 2026'));

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(hasRootFolder('Facturas 2026'), isTrue);
  });

  testWidgets('Cámara: guardar la captura abre el detalle sin errores', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(const MainShell()));
    await tester.pump();

    // Igual que MainShell._openCamera.
    tester.state<NavigatorState>(find.byType(Navigator).first).push(
      MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const CameraScreen()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(CameraScreen), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Capturar'));
    // Captura simulada (isolate) + copia + filtro + guardado en BD.
    for (var i = 0; i < 80 && find.byType(DocumentDetailScreen).evaluate().isEmpty; i++) {
      await settleIo(tester, rounds: 1);
    }
    await tester.pump(const Duration(milliseconds: 600));
    await settleIo(tester, rounds: 4);

    expect(tester.takeException(), isNull);
    expect(find.byType(CameraScreen), findsNothing);
    expect(find.byType(DocumentDetailScreen), findsOneWidget);
  });

  testWidgets('Detalle: renombrar documento desde el diálogo sin errores', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    final all = await tester.runAsync(() => h.container.read(documentsProvider(allDocumentsQuery).future));
    final d = all!.first;
    await tester.runAsync(() => h.container.read(documentProvider(d.id).future));
    await tester.pumpWidget(h.app(DocumentDetailScreen(documentId: d.id)));
    await tester.pump();

    await tester.tap(find.byTooltip('Renombrar'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Contrato firmado');
    await tester.tap(find.text('Guardar'));
    await settleUntil(
      tester,
      () => find.byType(AlertDialog).evaluate().isEmpty && find.text('Contrato firmado').evaluate().isNotEmpty,
    );

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Contrato firmado'), findsOneWidget);
  });

  testWidgets('Archivos: renombrar carpeta desde su menú sin errores', (tester) async {
    AppHarness.phoneViewport(tester);
    await h.prefetch(tester);
    await tester.pumpWidget(h.app(const MainShell(initialTab: ShellTab.files)));
    await tester.pump();

    await tester.runAsync(() => h.container.read(foldersProvider(null).future));
    final more = find.byTooltip('Opciones de carpeta');
    await tester.ensureVisible(more.first);
    await tester.tap(more.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Renombrar'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget, reason: 'el diálogo se abre con la hoja ya cerrada');
    await tester.enterText(find.byType(TextField), 'Renombrada');
    await tester.tap(find.text('Guardar'));
    await settleUntil(tester, () => hasRootFolder('Renombrada'));

    expect(tester.takeException(), isNull);
    expect(hasRootFolder('Renombrada'), isTrue);
  });
}
