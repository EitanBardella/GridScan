import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/presentation/screens/help_manual_screen.dart';
import 'package:gridscan/presentation/screens/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';

void main() {
  late AppHarness h;
  setUpAll(loadRealFonts);
  setUp(() async => h = await AppHarness.create(seed: false));

  test('el manual cubre todas las herramientas de la app', () {
    expect(helpSections.map((s) => s.title), [
      'Escaneo y modos',
      'Edición, censura y relleno rápido',
      'OCR y Smart Actions',
      'Lector PDF, Modo Lectura y Markdown',
      'Herramientas PDF',
      'Carpetas biométricas y respaldo ZIP',
    ]);
    for (final s in helpSections) {
      expect(s.items, isNotEmpty, reason: s.title);
    }
    final all = helpSections.expand((s) => s.items.map((i) => '${i.$1} ${i.$2}')).join('\n');
    for (final keyword in ['Censurar', 'Relleno rápido', 'Smart Actions', 'Reflow', 'Exportar subrayados (.md)',
        'Unir', 'Proteger', 'huella', 'Respaldo (.zip)']) {
      expect(all, contains(keyword), reason: keyword);
    }
  });

  testWidgets('Ajustes → Acerca de → Ayuda y Manual de Uso abre la guía por secciones', (tester) async {
    AppHarness.phoneViewport(tester);
    await tester.pumpWidget(h.app(const SettingsScreen()));
    await tester.pump();

    final tile = find.text('Ayuda y Manual de Uso');
    await tester.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byType(HelpManualScreen), findsOneWidget);
    expect(find.text('Escaneo y modos'), findsOneWidget);
    expect(find.text('Exportar a Markdown'), findsNothing, reason: 'secciones plegadas');

    final reader = find.text('Lector PDF, Modo Lectura y Markdown');
    await tester.scrollUntilVisible(reader, 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(reader);
    await tester.pumpAndSettle();
    expect(find.text('Modo Lectura (Reflow)'), findsOneWidget);
    expect(find.text('Exportar a Markdown'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
