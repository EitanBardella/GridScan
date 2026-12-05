import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../domain/domain.dart';
import 'common.dart';

/// Colores e iconos de cada tipo de carpeta (pantalla Archivos).
class FolderStyle {
  const FolderStyle({
    required this.tab,
    required this.tabDot,
    required this.boxBg,
    required this.boxFg,
    required this.icon,
    required this.peekIcon,
    required this.accent,
    required this.tilt,
  });

  final Color tab;
  final Color tabDot;
  final Color boxBg;
  final Color boxFg;
  final IconData icon;
  final IconData peekIcon;
  final Color accent;
  final double tilt;

  static FolderStyle of(DocumentFolder folder) {
    final base = switch (folder.icon) {
      FolderIcon.school => const FolderStyle(
        tab: AppColors.primary,
        tabDot: AppColors.onPrimary,
        boxBg: AppColors.primaryFixed,
        boxFg: AppColors.primary,
        icon: Symbols.menu_book,
        peekIcon: Symbols.school,
        accent: AppColors.primary,
        tilt: -2,
      ),
      FolderIcon.receipt => const FolderStyle(
        tab: AppColors.secondary,
        tabDot: AppColors.secondaryFixed,
        boxBg: AppColors.secondaryFixed,
        boxFg: AppColors.onSecondaryFixed,
        icon: Symbols.receipt_long,
        peekIcon: Symbols.receipt,
        accent: AppColors.secondary,
        tilt: 3,
      ),
      FolderIcon.personal => const FolderStyle(
        tab: AppColors.tertiary,
        tabDot: AppColors.tertiaryFixed,
        boxBg: AppColors.tertiaryFixed,
        boxFg: AppColors.onTertiaryFixed,
        icon: Symbols.badge,
        peekIcon: Symbols.draw,
        accent: AppColors.tertiary,
        tilt: -1,
      ),
      FolderIcon.legal => const FolderStyle(
        tab: AppColors.tertiaryContainer,
        tabDot: AppColors.onTertiaryContainer,
        boxBg: AppColors.tertiaryFixed,
        boxFg: AppColors.tertiary,
        icon: Symbols.gavel,
        peekIcon: Symbols.verified,
        accent: AppColors.tertiary,
        tilt: 2,
      ),
      FolderIcon.work => const FolderStyle(
        tab: AppColors.inverseSurface,
        tabDot: AppColors.inverseOnSurface,
        boxBg: AppColors.surfaceContainerHigh,
        boxFg: AppColors.onSurface,
        icon: Symbols.work,
        peekIcon: Symbols.work,
        accent: AppColors.onSurfaceVariant,
        tilt: 1,
      ),
      FolderIcon.folder => const FolderStyle(
        tab: AppColors.primaryContainer,
        tabDot: AppColors.primaryFixed,
        boxBg: AppColors.primaryFixed,
        boxFg: AppColors.primary,
        icon: Symbols.folder,
        peekIcon: Symbols.description,
        accent: AppColors.primary,
        tilt: -2,
      ),
    };
    final custom = folder.colorValue;
    if (custom == null) return base;
    return FolderStyle(
      tab: Color(custom),
      tabDot: base.tabDot,
      boxBg: base.boxBg,
      boxFg: base.boxFg,
      icon: base.icon,
      peekIcon: base.peekIcon,
      accent: base.accent,
      tilt: base.tilt,
    );
  }
}

/// Carpeta con pestaña, hoja asomando y "sobre" frontal (diseño Archivos).
class FolderCard extends StatelessWidget {
  const FolderCard({super.key, required this.folder, this.onTap, this.onMore});

  final DocumentFolder folder;
  final VoidCallback? onTap;
  final VoidCallback? onMore;

  static const double height = 164;

  @override
  Widget build(BuildContext context) {
    final s = FolderStyle.of(folder);
    return Pressable(
      onTap: onTap,
      onLongPress: onMore,
      scale: 0.98,
      semanticLabel: folder.isLocked ? 'Carpeta ${folder.name} (protegida)' : 'Carpeta ${folder.name}',
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            // Pestaña trasera.
            Positioned(
              left: 12,
              top: 0,
              child: Container(
                width: 80,
                height: 20,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: s.tab,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadius.lg),
                  ),
                ),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: s.tabDot,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            // Hoja asomando.
            Positioned(
              left: 24,
              right: 24,
              top: 8,
              height: 48,
              child: Transform.rotate(
                angle: s.tilt * math.pi / 180,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceContainerLowest,
                    borderRadius: BorderRadius.all(Radius.circular(6)),
                    boxShadow: [
                      BoxShadow(color: Color(0x14000000), blurRadius: 3),
                    ],
                  ),
                  // Protegida: no se insinúa el contenido.
                  child: folder.isLocked
                      ? const Center(child: Icon(Symbols.lock, size: 14, color: AppColors.outline))
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _bar(32, s.accent),
                            const SizedBox(height: 4),
                            _bar(48, AppColors.surfaceContainerHigh),
                            const Spacer(),
                            Align(
                              alignment: Alignment.bottomRight,
                              child: Icon(s.peekIcon, size: 10, color: s.accent),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            // Sobre frontal.
            Positioned(
              left: 0,
              right: 0,
              top: 20,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceContainerLowest,
                  borderRadius: AppRadius.xlAll,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x140F172A),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconBox(
                          icon: s.icon,
                          background: s.boxBg,
                          foreground: s.boxFg,
                        ),
                        if (folder.isLocked) ...[
                          const SizedBox(width: 6),
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(Symbols.lock, size: 16, color: AppColors.primary, fill: 1),
                          ),
                        ],
                        const Spacer(),
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: IconButton(
                            tooltip: 'Opciones de carpeta',
                            onPressed: onMore,
                            padding: EdgeInsets.zero,
                            iconSize: 16,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(28, 28),
                            ),
                            icon: const Icon(Symbols.more_vert),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      folder.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelLg.copyWith(
                        color: AppColors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        style: AppTypography.metadata.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                        children: [
                          TextSpan(
                            text: folder.isLocked
                                ? 'Protegida'
                                : folder.documentCount == 1
                                    ? '1 archivo'
                                    : '${folder.documentCount} archivos',
                          ),
                          const TextSpan(text: Formatters.separator),
                          TextSpan(
                            text: Formatters.fileSize(folder.totalSizeBytes),
                            style: TextStyle(
                              color: s.accent,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _bar(double w, Color c) => Container(
    width: w,
    height: 4,
    decoration: BoxDecoration(color: c, borderRadius: AppRadius.smAll),
  );
}

/// Chip compacto de carpeta para el acceso rápido de Inicio.
class FolderChip extends StatelessWidget {
  const FolderChip({super.key, required this.folder, this.onTap});

  final DocumentFolder folder;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = FolderStyle.of(folder);
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.pill,
          boxShadow: AppShadows.card,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBox(
              icon: s.icon,
              background: s.boxBg,
              foreground: s.boxFg,
              size: 30,
              iconSize: 17,
              radius: AppRadius.full,
            ),
            const SizedBox(width: 8),
            Text(
              folder.name,
              style: AppTypography.labelLg.copyWith(color: AppColors.onSurface),
            ),
            const SizedBox(width: 6),
            Text(
              '${folder.documentCount}',
              style: AppTypography.labelMd.copyWith(
                color: s.accent,
                fontWeight: FontWeight.w700,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
