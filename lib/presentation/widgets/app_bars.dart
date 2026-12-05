import 'dart:ui' show ImageFilter;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import 'common.dart';
import 'gridscan_logo.dart';

/// Cabecera fija translúcida con marca y búsqueda opcional (todas las pestañas).
class GridScanTopBar extends StatelessWidget implements PreferredSizeWidget {
  const GridScanTopBar({super.key, this.onSearch});

  final VoidCallback? onSearch;

  @override
  Size get preferredSize => const Size.fromHeight(AppSpacing.appBarHeight);

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLowest.withValues(alpha: 0.8),
            boxShadow: AppShadows.header,
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: AppSpacing.appBarHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.margin,
                ),
                child: Row(
                  children: [
                    const GridScanLogo(size: 40),
                    const SizedBox(width: AppSpacing.sm),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppConstants.appName,
                          style: AppTypography.headlineSm.copyWith(
                            color: AppColors.onSurface,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: AppColors.secondary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Symbols.offline_pin,
                              size: 13,
                              color: AppColors.secondary,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              'Local y privado',
                              style: AppTypography.labelSm.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (onSearch != null)
                      IconButton(
                        tooltip: 'Buscar',
                        onPressed: onSearch,
                        icon: const Icon(Symbols.search),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pestañas de la navegación principal (sin contar la cámara central).
enum ShellTab {
  home('Inicio', LucideIcons.house),
  tools('Herramientas', LucideIcons.layoutGrid),
  files('Archivos', LucideIcons.folder),
  settings('Ajustes', LucideIcons.settings);

  const ShellTab(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Barra inferior flotante (píldora blanca de radio 32) con iconos Lucide y
/// botón central destacado de cámara con degradado azul → cian.
class GridScanBottomNav extends StatelessWidget {
  const GridScanBottomNav({
    super.key,
    required this.current,
    required this.onSelect,
    required this.onCamera,
  });

  final ShellTab current;
  final ValueChanged<ShellTab> onSelect;
  final VoidCallback onCamera;

  @override
  Widget build(BuildContext context) {
    Widget item(ShellTab tab) => Expanded(
      child: _NavItem(
        tab: tab,
        selected: tab == current,
        onTap: () => onSelect(tab),
      ),
    );

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.margin,
          0,
          AppSpacing.margin,
          AppSpacing.margin,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 448),
            child: Container(
              height: AppSpacing.bottomNavHeight,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.all(Radius.circular(32)),
                boxShadow: AppShadows.bottomNav,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  item(ShellTab.home),
                  item(ShellTab.tools),
                  Expanded(child: _CameraButton(onTap: onCamera)),
                  item(ShellTab.files),
                  item(ShellTab.settings),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final ShellTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.brandBlue : AppColors.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 28,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.08 : 1,
              duration: AppDurations.medium,
              child: Icon(tab.icon, size: 22, color: color),
            ),
            AnimatedSize(
              duration: AppDurations.medium,
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tab.label,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: AppTypography.labelSm.copyWith(
                            fontSize: 10,
                            color: color,
                            fontWeight: FontWeight.w700,
                            height: 1,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraButton extends StatelessWidget {
  const _CameraButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OverflowBox(
      maxHeight: 96,
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Pressable(
          onTap: onTap,
          scale: 0.92,
          semanticLabel: 'Cámara',
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: AppColors.navActiveGradient,
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.surfaceContainerLowest,
                width: 4,
              ),
              boxShadow: AppShadows.primaryGlow,
            ),
            child: const Icon(
              LucideIcons.camera,
              size: 24,
              color: AppColors.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
