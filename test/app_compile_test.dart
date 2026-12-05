import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/theme/app_theme.dart';
import 'package:gridscan/main.dart';
import 'package:material_ui/material_ui.dart';

/// Importa todo el árbol de la app para garantizar que compila.
/// (No se hace `pumpWidget`: google_fonts intentaría descargar Inter en tests.)
void main() {
  test('la app y el tema compilan y exponen los tokens de design_refs', () {
    expect(const GridScanApp(), isA<Widget>());
    expect(AppTheme.lightColorScheme.primary, AppColors.primary);
    expect(AppTheme.lightColorScheme.surface, const Color(0xFFF8F9FA));
    expect(AppTheme.scannerColorScheme.surface, AppColors.scannerBackground);
  });
}
