import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_dimens.dart';
import 'app_typography.dart';

export 'app_colors.dart';
export 'app_dimens.dart';
export 'app_typography.dart';

/// Tema de GridScan basado en el sistema "Precision Scan" de `design_refs`.
///
/// - [light]: tema principal de la app (lienzo #F8F9FA, superficies blancas).
/// - [scanner]: tema oscuro sin distracciones para visor de cámara y recorte.
abstract final class AppTheme {
  static const ColorScheme lightColorScheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.primary,
    onPrimary: AppColors.onPrimary,
    primaryContainer: AppColors.primaryContainer,
    onPrimaryContainer: AppColors.onPrimaryContainer,
    primaryFixed: AppColors.primaryFixed,
    primaryFixedDim: AppColors.primaryFixedDim,
    onPrimaryFixed: AppColors.onPrimaryFixed,
    onPrimaryFixedVariant: AppColors.onPrimaryFixedVariant,
    secondary: AppColors.secondary,
    onSecondary: AppColors.onSecondary,
    secondaryContainer: AppColors.secondaryContainer,
    onSecondaryContainer: AppColors.onSecondaryContainer,
    secondaryFixed: AppColors.secondaryFixed,
    secondaryFixedDim: AppColors.secondaryFixedDim,
    onSecondaryFixed: AppColors.onSecondaryFixed,
    onSecondaryFixedVariant: AppColors.onSecondaryFixedVariant,
    tertiary: AppColors.tertiary,
    onTertiary: AppColors.onTertiary,
    tertiaryContainer: AppColors.tertiaryContainer,
    onTertiaryContainer: AppColors.onTertiaryContainer,
    tertiaryFixed: AppColors.tertiaryFixed,
    tertiaryFixedDim: AppColors.tertiaryFixedDim,
    onTertiaryFixed: AppColors.onTertiaryFixed,
    onTertiaryFixedVariant: AppColors.onTertiaryFixedVariant,
    error: AppColors.error,
    onError: AppColors.onError,
    errorContainer: AppColors.errorContainer,
    onErrorContainer: AppColors.onErrorContainer,
    surface: AppColors.surface,
    onSurface: AppColors.onSurface,
    surfaceDim: AppColors.surfaceDim,
    surfaceBright: AppColors.surfaceBright,
    surfaceContainerLowest: AppColors.surfaceContainerLowest,
    surfaceContainerLow: AppColors.surfaceContainerLow,
    surfaceContainer: AppColors.surfaceContainer,
    surfaceContainerHigh: AppColors.surfaceContainerHigh,
    surfaceContainerHighest: AppColors.surfaceContainerHighest,
    onSurfaceVariant: AppColors.onSurfaceVariant,
    outline: AppColors.outline,
    outlineVariant: AppColors.outlineVariant,
    shadow: AppColors.ink,
    scrim: AppColors.scannerBackground,
    inverseSurface: AppColors.inverseSurface,
    onInverseSurface: AppColors.inverseOnSurface,
    inversePrimary: AppColors.inversePrimary,
    surfaceTint: AppColors.surfaceTint,
  );

  /// Esquema del visor de cámara (#090D16 + controles blancos + guías cyan).
  static const ColorScheme scannerColorScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.brandBlue,
    onPrimary: AppColors.onPrimary,
    primaryContainer: AppColors.primary,
    onPrimaryContainer: AppColors.onPrimaryContainer,
    secondary: AppColors.brandCyan,
    onSecondary: AppColors.onSecondaryFixed,
    secondaryContainer: AppColors.secondaryContainer,
    onSecondaryContainer: AppColors.onSecondaryFixed,
    tertiary: AppColors.tertiaryFixedDim,
    onTertiary: AppColors.onTertiaryFixed,
    error: AppColors.errorContainer,
    onError: AppColors.onErrorContainer,
    surface: AppColors.scannerBackground,
    onSurface: AppColors.scannerOnSurface,
    surfaceContainerLowest: AppColors.scannerBackground,
    surfaceContainerLow: Color(0xFF111725),
    surfaceContainer: Color(0xFF161D2C),
    surfaceContainerHigh: Color(0xFF1D2535),
    surfaceContainerHighest: Color(0xFF252E40),
    onSurfaceVariant: Color(0xFFC3C6D7),
    outline: Color(0xFF8D90A0),
    outlineVariant: Color(0xFF434655),
    shadow: Colors.black,
    scrim: AppColors.scannerScrim,
    inverseSurface: AppColors.surface,
    onInverseSurface: AppColors.onSurface,
    inversePrimary: AppColors.primary,
    surfaceTint: Colors.transparent,
  );

  static ThemeData get light => _build(lightColorScheme);

  static ThemeData get scanner => _build(scannerColorScheme);

  static ThemeData _build(ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final textTheme = AppTypography.textTheme(
      scheme.onSurface,
      scheme.onSurfaceVariant,
    );
    final hairline = isDark ? scheme.outlineVariant : AppColors.border;
    final cardColor = scheme.surfaceContainerLowest;

    return ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      scaffoldBackgroundColor: scheme.surface,
      canvasColor: scheme.surface,
      dividerColor: hairline,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,

      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? Colors.transparent : cardColor,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        toolbarHeight: AppSpacing.appBarHeight,
        titleTextStyle: AppTypography.headlineSm.copyWith(
          color: scheme.onSurface,
        ),
        iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),

      iconTheme: IconThemeData(color: scheme.onSurfaceVariant, size: 22),

      cardTheme: CardThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        shadowColor: AppColors.ink.withValues(alpha: 0.06),
        elevation: 2,
        margin: EdgeInsets.zero,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
        clipBehavior: Clip.antiAlias,
      ),

      dividerTheme: DividerThemeData(
        color: hairline,
        thickness: 1,
        space: 1,
      ),

      // Primario: relleno #2563EB, etiqueta label-lg blanca, alto 48, radio 8.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brandBlue,
          foregroundColor: AppColors.onPrimary,
          disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.12),
          disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
          minimumSize: const Size(64, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: AppTypography.labelLg,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cardColor,
          foregroundColor: scheme.primary,
          surfaceTintColor: Colors.transparent,
          shadowColor: AppColors.ink.withValues(alpha: 0.18),
          elevation: 3,
          minimumSize: const Size(64, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: AppTypography.labelLg.copyWith(fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
        ),
      ),

      // Secundario / tonal: #EFF6FF con texto #2563EB.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: isDark ? scheme.onSurface : AppColors.brandBlue,
          backgroundColor: isDark ? Colors.transparent : AppColors.tonalBlue,
          side: BorderSide(
            color: isDark ? scheme.outlineVariant : Colors.transparent,
          ),
          minimumSize: const Size(64, AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: AppTypography.labelLg,
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? scheme.onSurface : AppColors.brandBlue,
          textStyle: AppTypography.labelLg,
          minimumSize: const Size(48, AppSpacing.minTouchTarget),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        ),
      ),

      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurfaceVariant,
          highlightColor: scheme.surfaceContainer,
          minimumSize: const Size(44, 44),
          iconSize: 22,
        ),
      ),

      // Scan FAB: squircle 56 px, radio 16, #2563EB, icono blanco.
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.brandBlue,
        foregroundColor: AppColors.onPrimary,
        elevation: 4,
        highlightElevation: 6,
        sizeConstraints: BoxConstraints.tightFor(
          width: AppSpacing.fabSize,
          height: AppSpacing.fabSize,
        ),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
      ),

      // Chips de filtro: radio 8, borde #E2E8F0; seleccionado #EFF6FF + #2563EB.
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? scheme.surfaceContainer : cardColor,
        selectedColor: isDark ? AppColors.brandBlue : AppColors.tonalBlue,
        disabledColor: scheme.surfaceContainerHigh,
        checkmarkColor: isDark ? AppColors.onPrimary : AppColors.brandBlue,
        labelStyle: AppTypography.labelMd.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        secondaryLabelStyle: AppTypography.labelMd.copyWith(
          color: isDark ? AppColors.onPrimary : AppColors.brandBlue,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        side: WidgetStateBorderSide.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.selected)
                ? AppColors.brandBlue
                : hairline,
          ),
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
        showCheckmark: false,
      ),

      // Inputs: outlined, relleno blanco, borde #CBD5E1 → 2 px #2563EB al foco.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? scheme.surfaceContainer : cardColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        hintStyle: AppTypography.bodyMd.copyWith(color: scheme.onSurfaceVariant),
        labelStyle: AppTypography.bodyMd.copyWith(color: scheme.onSurfaceVariant),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(
            color: isDark ? scheme.outlineVariant : AppColors.inputBorder,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(
            color: isDark ? scheme.outlineVariant : AppColors.inputBorder,
          ),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: AppColors.brandBlue, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.mdAll,
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
      ),

      // Checkbox / radio: activo #2563EB con check blanco, inactivo #94A3B8.
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.brandBlue
              : Colors.transparent,
        ),
        checkColor: const WidgetStatePropertyAll(AppColors.onPrimary),
        side: const BorderSide(color: AppColors.controlInactive, width: 2),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.brandBlue
              : AppColors.controlInactive,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.onPrimary
              : AppColors.controlInactive,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.brandBlue
              : scheme.surfaceContainerHigh,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),

      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: AppTypography.bodyLg.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        subtitleTextStyle: AppTypography.metadata.copyWith(
          color: scheme.onSurfaceVariant,
        ),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: cardColor,
        showDragHandle: true,
        dragHandleColor: scheme.outlineVariant,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
        titleTextStyle: AppTypography.headlineSm.copyWith(
          color: scheme.onSurface,
        ),
        contentTextStyle: AppTypography.bodyMd.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: cardColor,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        textStyle: AppTypography.bodyMd.copyWith(color: scheme.onSurface),
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.inverseSurface,
        contentTextStyle: AppTypography.bodyMd.copyWith(
          color: AppColors.inverseOnSurface,
        ),
        actionTextColor: AppColors.inversePrimary,
        shape: const RoundedRectangleBorder(borderRadius: AppRadius.lgAll),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.brandCyan,
        linearTrackColor: scheme.surfaceContainerHigh,
        circularTrackColor: scheme.surfaceContainerHigh,
      ),

      // Segmented pill (Recientes / Documentos / PDF).
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.onPrimary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: AppTypography.labelLg,
        unselectedLabelStyle: AppTypography.labelLg.copyWith(
          fontWeight: FontWeight.w500,
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        indicator: const BoxDecoration(
          color: AppColors.primaryContainer,
          borderRadius: AppRadius.pill,
          boxShadow: [
            BoxShadow(
              color: Color(0x662563EB),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        height: AppSpacing.bottomNavHeight,
        elevation: 0,
        indicatorColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => AppTypography.labelSm.copyWith(
            fontWeight: FontWeight.w700,
            color: states.contains(WidgetState.selected)
                ? AppColors.brandBlue
                : scheme.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 22,
            color: states.contains(WidgetState.selected)
                ? AppColors.onPrimary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),

      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardColor,
        indicatorColor: AppColors.tonalBlue,
        selectedIconTheme: const IconThemeData(color: AppColors.brandBlue),
        unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
        selectedLabelTextStyle: AppTypography.labelMd.copyWith(
          color: AppColors.brandBlue,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: AppTypography.labelMd.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),

      badgeTheme: const BadgeThemeData(
        backgroundColor: AppColors.primaryFixed,
        textColor: AppColors.primary,
      ),
    );
  }
}
