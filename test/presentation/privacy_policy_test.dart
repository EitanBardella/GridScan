import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/presentation/screens/privacy_policy_screen.dart';
import 'package:gridscan/presentation/screens/settings_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';

void main() {
  late AppHarness h;
  setUpAll(loadRealFonts);
  setUp(() async => h = await AppHarness.create(seed: false));

  test('la política cubre las cuatro cláusulas obligatorias', () {
    expect(legalClauses.map((c) => c.title), [
      '1. Procesamiento 100 % local y privacidad',
      '2. Propiedad intelectual y derechos de autor',
      '3. Exención de responsabilidad y garantías',
      '4. Licencias de código abierto',
    ]);
    String text(int i) => [...legalClauses[i].paragraphs, ...legalClauses[i].bullets].join('\n');
    for (final k in ['telemetría', 'OCR', 'servidores externos', 'cuentas']) {
      expect(text(0), contains(k), reason: k);
    }
    for (final k in ['único responsable', 'derechos de autor', 'libros, apuntes']) {
      expect(text(1), contains(k), reason: k);
    }
    for (final k in ['"tal cual"', 'as is', 'pérdida de datos', 'contraseñas', '.zip', 'censura']) {
      expect(text(2), contains(k), reason: k);
    }
    for (final k in ['Flutter', 'ML Kit', 'PDFium', 'pdfrx', 'pdf', 'pointycastle', 'MIT', 'BSD', 'Apache 2.0']) {
      expect(text(3), contains(k), reason: k);
    }
  });

  testWidgets('Ajustes → Acerca de → Política de privacidad y términos abre la pantalla legal', (tester) async {
    AppHarness.phoneViewport(tester);
    await tester.pumpWidget(h.app(const SettingsScreen()));
    await tester.pump();

    final tile = find.text('Política de privacidad y términos');
    await tester.scrollUntilVisible(tile, 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
    expect(find.text('Privacidad y términos'), findsOneWidget);
    expect(find.text('1. Procesamiento 100 % local y privacidad'), findsOneWidget);

    final licenses = find.text('Ver licencias completas');
    await tester.scrollUntilVisible(licenses, 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('4. Licencias de código abierto'), findsOneWidget);
    await tester.tap(licenses);
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
