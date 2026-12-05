import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Escala tipográfica Inter de DESIGN.md.
///
/// `height` = lineHeight / fontSize y `letterSpacing` = em × fontSize,
/// para reproducir exactamente los valores CSS.
abstract final class AppTypography {
  static const String fontFamily = 'Inter';

  /// En tests se desactiva para no descargar Inter por red: se usa la familia
  /// `Inter` "a pelo" (que el test puede registrar con `FontLoader`).
  /// Debe fijarse antes del primer acceso a cualquier estilo.
  static bool useGoogleFonts = true;

  static TextStyle _inter({
    required double size,
    required double lineHeight,
    required FontWeight weight,
    double letterSpacingEm = 0,
  }) {
    if (!useGoogleFonts) {
      return TextStyle(
        fontFamily: fontFamily,
        fontSize: size,
        height: lineHeight / size,
        fontWeight: weight,
        letterSpacing: letterSpacingEm * size,
      );
    }
    return GoogleFonts.inter(
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      letterSpacing: letterSpacingEm * size,
    );
  }

  static final TextStyle displaySm = _inter(
    size: 36, lineHeight: 44, weight: FontWeight.w700, letterSpacingEm: -0.02,
  );
  static final TextStyle displaySmMobile = _inter(
    size: 28, lineHeight: 36, weight: FontWeight.w700, letterSpacingEm: -0.02,
  );
  static final TextStyle headlineLg = _inter(
    size: 24, lineHeight: 32, weight: FontWeight.w600, letterSpacingEm: -0.015,
  );
  static final TextStyle headlineMd = _inter(
    size: 20, lineHeight: 28, weight: FontWeight.w600, letterSpacingEm: -0.01,
  );
  static final TextStyle headlineSm = _inter(
    size: 18, lineHeight: 24, weight: FontWeight.w600, letterSpacingEm: -0.01,
  );
  static final TextStyle bodyLg = _inter(
    size: 16, lineHeight: 24, weight: FontWeight.w400,
  );
  static final TextStyle bodyMd = _inter(
    size: 14, lineHeight: 20, weight: FontWeight.w400,
  );
  static final TextStyle bodySm = _inter(
    size: 12, lineHeight: 16, weight: FontWeight.w400, letterSpacingEm: 0.01,
  );
  static final TextStyle labelLg = _inter(
    size: 14, lineHeight: 20, weight: FontWeight.w600, letterSpacingEm: 0.01,
  );
  static final TextStyle labelMd = _inter(
    size: 12, lineHeight: 16, weight: FontWeight.w500, letterSpacingEm: 0.02,
  );
  static final TextStyle labelSm = _inter(
    size: 11, lineHeight: 14, weight: FontWeight.w500, letterSpacingEm: 0.03,
  );

  /// Numerales tabulares para tamaños, páginas y fechas (DESIGN.md).
  static const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

  /// `body-sm` con numerales tabulares — metadatos de listas de documentos.
  static TextStyle get metadata =>
      bodySm.copyWith(fontFeatures: tabularFigures);

  /// Mapeo de la escala de diseño a los roles de [TextTheme] de Material 3.
  static TextTheme textTheme(Color onSurface, Color onSurfaceVariant) {
    return TextTheme(
      displayLarge: displaySm.copyWith(color: onSurface),
      displayMedium: displaySm.copyWith(color: onSurface),
      displaySmall: displaySmMobile.copyWith(color: onSurface),
      headlineLarge: headlineLg.copyWith(color: onSurface),
      headlineMedium: headlineMd.copyWith(color: onSurface),
      headlineSmall: headlineSm.copyWith(color: onSurface),
      titleLarge: headlineMd.copyWith(color: onSurface),
      titleMedium: bodyLg.copyWith(
        color: onSurface,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: labelLg.copyWith(color: onSurface),
      bodyLarge: bodyLg.copyWith(color: onSurface),
      bodyMedium: bodyMd.copyWith(color: onSurface),
      bodySmall: bodySm.copyWith(color: onSurfaceVariant),
      labelLarge: labelLg.copyWith(color: onSurface),
      labelMedium: labelMd.copyWith(color: onSurfaceVariant),
      labelSmall: labelSm.copyWith(color: onSurfaceVariant),
    );
  }
}
