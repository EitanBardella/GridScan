import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Escala ligeramente el hijo al pulsar (`active:scale-95` de los prototipos).
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final String? semanticLabel;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: AppDurations.fast,
          curve: Curves.easeOut,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Contenedor de icono 40×40 con radio 12 (`w-10 h-10 rounded-xl`).
class IconBox extends StatelessWidget {
  const IconBox({
    super.key,
    required this.icon,
    required this.background,
    required this.foreground,
    this.size = 40,
    this.iconSize = 22,
    this.radius = AppRadius.lg,
    this.gradient,
    this.shadow,
    this.fill = 0,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final double size;
  final double iconSize;
  final double radius;
  final Gradient? gradient;
  final List<BoxShadow>? shadow;
  final double fill;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: gradient == null ? background : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadow,
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: foreground, fill: fill),
    );
  }
}

/// Píldora pequeña de estado (Firmado, OCR Extraído, Cifrado…).
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
    this.radius = 6,
  });

  final String label;
  final IconData? icon;
  final Color foreground;
  final Color background;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelSm.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Contador en píldora (`bg-primary-fixed text-primary`).
class CountPill extends StatelessWidget {
  const CountPill(
    this.text, {
    super.key,
    this.background = AppColors.primaryFixed,
    this.foreground = AppColors.primary,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppRadius.pill,
      ),
      child: Text(
        text,
        style: AppTypography.labelSm.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Cabecera de sección: icono opcional + título + trailing.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
    this.badge,
  });

  final String title;
  final IconData? icon;
  final Widget? badge;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.headlineSm.copyWith(
                    color: AppColors.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (badge != null) ...[const SizedBox(width: 8), badge!],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ],
    );
  }
}

/// Botón-píldora (`rounded-full px-3 py-1.5 label-md`).
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.background = AppColors.surfaceContainerLow,
    this.foreground = AppColors.onSurfaceVariant,
    this.iconColor,
  });

  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onTap;
  final Color background;
  final Color foreground;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: AppRadius.pill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: iconColor ?? foreground),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: AppTypography.labelMd.copyWith(color: foreground),
            ),
            if (trailingIcon != null) ...[
              const SizedBox(width: 2),
              Icon(trailingIcon, size: 16, color: AppColors.onSurfaceVariant),
            ],
          ],
        ),
      ),
    );
  }
}

/// Botón con degradado primario (`from-primary to-primary-container`).
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.icon,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.primary, AppColors.primaryContainer],
          ),
          borderRadius: AppRadius.lgAll,
          boxShadow: [
            BoxShadow(
              color: Color(0x33004AC6),
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: AppColors.onPrimary),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTypography.labelLg.copyWith(color: AppColors.onPrimary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interruptor de los prototipos: degradado azul→cian con ✓ o gris con ✕.
class DesignSwitch extends StatelessWidget {
  const DesignSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.onDarkSurface = false,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool onDarkSurface;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: semanticLabel,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: AppDurations.medium,
          width: 48,
          height: 24,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            borderRadius: AppRadius.pill,
            gradient: value
                ? const LinearGradient(
                    colors: [AppColors.primary, AppColors.secondaryContainer],
                  )
                : null,
            color: value
                ? null
                : onDarkSurface
                ? Colors.white.withValues(alpha: 0.3)
                : AppColors.surfaceContainerHighest,
            boxShadow: value
                ? const [BoxShadow(color: Color(0x6657DFFE), blurRadius: 12)]
                : null,
          ),
          child: AnimatedAlign(
            duration: AppDurations.medium,
            curve: Curves.easeOut,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 20,
              height: 20,
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Color(0x26000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Icon(
                value ? Symbols.check : Symbols.close,
                size: 12,
                color: value ? AppColors.primary : AppColors.outline,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Imagen de página desde disco con respaldo dibujado si falta el archivo.
class PageImage extends StatelessWidget {
  const PageImage({
    super.key,
    this.path,
    this.fit = BoxFit.cover,
    this.cacheWidth,
  });

  final String? path;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) return const PaperSketch();
    return Image.file(
      File(p),
      fit: fit,
      cacheWidth: cacheWidth,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const PaperSketch(),
    );
  }
}

/// Hoja dibujada con líneas (miniatura vacía de los prototipos).
class PaperSketch extends StatelessWidget {
  const PaperSketch({super.key, this.accent = AppColors.outlineVariant});

  final Color accent;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surfaceContainerLowest,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth;
          Widget line(double f) => Container(
            width: w * f,
            height: (c.maxHeight * 0.03).clamp(1.5, 4),
            margin: EdgeInsets.only(bottom: c.maxHeight * 0.06),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: AppRadius.smAll,
            ),
          );
          return Padding(
            padding: EdgeInsets.all(w * 0.14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [line(0.72), line(0.6), line(0.45)],
            ),
          );
        },
      ),
    );
  }
}

/// Estado vacío centrado con icono, título y acción opcional.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.xlAll,
        boxShadow: AppShadows.card,
      ),
      child: Column(
        children: [
          IconBox(
            icon: icon,
            background: AppColors.primaryFixed,
            foreground: AppColors.primary,
            size: 52,
            iconSize: 26,
            radius: AppRadius.xl,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTypography.headlineSm.copyWith(
              color: AppColors.onSurface,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMd.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// Bloque de carga / error para `AsyncValue`.
class LoadingBlock extends StatelessWidget {
  const LoadingBlock({super.key, this.height = 160});
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: const Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
  );
}

class ErrorBlock extends StatelessWidget {
  const ErrorBlock({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Symbols.error,
    title: 'Algo salió mal',
    message: message,
    action: onRetry == null
        ? null
        : OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
  );
}
