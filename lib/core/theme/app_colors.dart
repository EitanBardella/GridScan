import 'package:material_ui/material_ui.dart';

/// Paleta "Precision Scan" extraída de `design_refs/.../precision_scan/DESIGN.md`
/// y de la configuración Tailwind de los HTML exportados desde Stitch.
abstract final class AppColors {
  // ---------------------------------------------------------------------------
  // Tokens Material 3 (idénticos a tailwind.config de design_refs)
  // ---------------------------------------------------------------------------
  static const Color primary = Color(0xFF004AC6);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFF2563EB);
  static const Color onPrimaryContainer = Color(0xFFEEEFFF);
  static const Color inversePrimary = Color(0xFFB4C5FF);
  static const Color surfaceTint = Color(0xFF0053DB);

  static const Color primaryFixed = Color(0xFFDBE1FF);
  static const Color primaryFixedDim = Color(0xFFB4C5FF);
  static const Color onPrimaryFixed = Color(0xFF00174B);
  static const Color onPrimaryFixedVariant = Color(0xFF003EA8);

  static const Color secondary = Color(0xFF00687A);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color secondaryContainer = Color(0xFF57DFFE);
  static const Color onSecondaryContainer = Color(0xFF006172);

  static const Color secondaryFixed = Color(0xFFACEDFF);
  static const Color secondaryFixedDim = Color(0xFF4CD7F6);
  static const Color onSecondaryFixed = Color(0xFF001F26);
  static const Color onSecondaryFixedVariant = Color(0xFF004E5C);

  static const Color tertiary = Color(0xFF943700);
  static const Color onTertiary = Color(0xFFFFFFFF);
  static const Color tertiaryContainer = Color(0xFFBC4800);
  static const Color onTertiaryContainer = Color(0xFFFFEDE6);

  static const Color tertiaryFixed = Color(0xFFFFDBCD);
  static const Color tertiaryFixedDim = Color(0xFFFFB596);
  static const Color onTertiaryFixed = Color(0xFF360F00);
  static const Color onTertiaryFixedVariant = Color(0xFF7D2D00);

  static const Color error = Color(0xFFBA1A1A);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onErrorContainer = Color(0xFF93000A);

  static const Color background = Color(0xFFF8F9FA);
  static const Color onBackground = Color(0xFF191C1D);

  static const Color surface = Color(0xFFF8F9FA);
  static const Color surfaceDim = Color(0xFFD9DADB);
  static const Color surfaceBright = Color(0xFFF8F9FA);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFF3F4F5);
  static const Color surfaceContainer = Color(0xFFEDEEEF);
  static const Color surfaceContainerHigh = Color(0xFFE7E8E9);
  static const Color surfaceContainerHighest = Color(0xFFE1E3E4);
  static const Color surfaceVariant = Color(0xFFE1E3E4);
  static const Color onSurface = Color(0xFF191C1D);
  static const Color onSurfaceVariant = Color(0xFF434655);

  static const Color inverseSurface = Color(0xFF2E3132);
  static const Color inverseOnSurface = Color(0xFFF0F1F2);

  static const Color outline = Color(0xFF737686);
  static const Color outlineVariant = Color(0xFFC3C6D7);

  // ---------------------------------------------------------------------------
  // Colores de marca (DESIGN.md → "Colors")
  // ---------------------------------------------------------------------------
  /// Royal Blue para CTAs, indicadores de navegación activos y FAB.
  static const Color brandBlue = Color(0xFF2563EB);

  /// Cyan vibrante: bordes de detección, OCR, progreso y badges inteligentes.
  static const Color brandCyan = Color(0xFF06B6D4);

  /// Relleno tonal (botón secundario / chip seleccionado).
  static const Color tonalBlue = Color(0xFFEFF6FF);

  /// Tinta principal (títulos y cuerpo) y secundaria (metadatos).
  static const Color ink = Color(0xFF0F172A);
  static const Color inkMuted = Color(0xFF475569);

  /// Divisores hairline, bordes de inputs y checkbox inactivo.
  static const Color border = Color(0xFFE2E8F0);
  static const Color inputBorder = Color(0xFFCBD5E1);
  static const Color controlInactive = Color(0xFF94A3B8);

  // ---------------------------------------------------------------------------
  // Modo escáner (visor de cámara / recorte)
  // ---------------------------------------------------------------------------
  static const Color scannerBackground = Color(0xFF090D16);
  static const Color scannerScrim = Color(0xB8090D16); // rgba(9,13,22,0.72)
  static const Color scannerOnSurface = Color(0xFFFFFFFF);
  static const Color edgeDetection = brandCyan;

  // ---------------------------------------------------------------------------
  // Badges de estado de documento (tarjetas de "Archivos recientes")
  // ---------------------------------------------------------------------------
  static const Color badgeSignedFg = Color(0xFF047857); // emerald-700
  static const Color badgeSignedBg = Color(0x1A10B981); // emerald-500/10
  static const Color badgeStudyFg = Color(0xFF7E22CE); // purple-700
  static const Color badgeStudyBg = Color(0x1AA855F7); // purple-500/10
  static const Color badgeEncryptedFg = Color(0xFFB45309); // amber-700
  static const Color badgeEncryptedBg = Color(0x1AF59E0B); // amber-500/10
  static const Color badgeOcrFg = onSecondaryContainer;
  static const Color badgeOcrBg = Color(0x4D57DFFE); // secondary-container/30

  // ---------------------------------------------------------------------------
  // Degradados
  // ---------------------------------------------------------------------------
  /// Tarjeta hero "Escanear nuevo documento".
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryContainer, primary, secondaryContainer],
  );

  /// Botón activo flotante de la barra de navegación inferior.
  static const LinearGradient navActiveGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandBlue, brandCyan],
  );
}
