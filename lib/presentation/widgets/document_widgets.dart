import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../domain/domain.dart';
import 'common.dart';

/// "Hoy, 10:42 • 4 págs • 2.4 MB".
String documentMetadata(DocumentProject d) => [
  Formatters.relativeDate(d.updatedAt),
  Formatters.pageCount(d.pageCount),
  Formatters.fileSize(d.totalSizeBytes),
].join(Formatters.separator);

/// Etiqueta corta del tipo (esquina de la miniatura).
({String label, Color bg, Color fg}) documentKindTag(DocumentProject d) {
  if (d.hasPdf) {
    return (label: 'PDF', bg: AppColors.error, fg: AppColors.onError);
  }
  return switch (d.kind) {
    DocumentKind.idCard => (
      label: 'ID',
      bg: AppColors.secondary,
      fg: AppColors.onSecondary,
    ),
    DocumentKind.book => (
      label: 'LIB',
      bg: AppColors.tertiary,
      fg: AppColors.onTertiary,
    ),
    DocumentKind.receipt => (
      label: 'REC',
      bg: AppColors.secondary,
      fg: AppColors.onSecondary,
    ),
    DocumentKind.document => (
      label: 'DOC',
      bg: AppColors.primary,
      fg: AppColors.onPrimary,
    ),
  };
}

/// Badges de estado de la tarjeta (máx. 2, por prioridad).
List<StatusBadge> documentBadges(DocumentProject d) => [
  if (d.isSigned)
    const StatusBadge(
      label: 'Firmado',
      icon: Symbols.draw,
      foreground: AppColors.badgeSignedFg,
      background: AppColors.badgeSignedBg,
    ),
  if (d.hasOcr)
    const StatusBadge(
      label: 'OCR Extraído',
      icon: Symbols.document_scanner,
      foreground: AppColors.badgeOcrFg,
      background: AppColors.badgeOcrBg,
    ),
  if (d.isEncrypted)
    const StatusBadge(
      label: 'Cifrado',
      icon: Symbols.shield,
      foreground: AppColors.badgeEncryptedFg,
      background: AppColors.badgeEncryptedBg,
    ),
  if (d.kind == DocumentKind.book)
    const StatusBadge(
      label: 'Estudio',
      icon: Symbols.school,
      foreground: AppColors.badgeStudyFg,
      background: AppColors.badgeStudyBg,
    ),
].take(2).toList();

class _KindTag extends StatelessWidget {
  const _KindTag(this.document, {this.fontSize = 8});
  final DocumentProject document;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final tag = documentKindTag(document);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(color: tag.bg, borderRadius: AppRadius.smAll),
      child: Text(
        tag.label,
        style: AppTypography.labelSm.copyWith(
          fontSize: fontSize,
          height: 1.2,
          color: tag.fg,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Miniatura 48×64 con hojas apiladas detrás (efecto 3D de Inicio).
class DocumentStackThumbnail extends StatelessWidget {
  const DocumentStackThumbnail(
    this.document, {
    super.key,
    this.size = AppSpacing.listThumbnail,
  });

  final DocumentProject document;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final multi = document.pageCount > 1;
    Widget layer(double deg, double scale, Color color, double opacity) =>
        Positioned.fill(
          child: Opacity(
            opacity: opacity,
            child: Transform.rotate(
              angle: deg * math.pi / 180,
              child: Transform.scale(
                scale: scale,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: const [
                      BoxShadow(color: Color(0x0F000000), blurRadius: 2),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

    return SizedBox.fromSize(
      size: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (multi) layer(-6, 0.95, AppColors.surfaceContainerHigh, 0.5),
          layer(
            multi ? -3 : 4,
            0.97,
            multi ? AppColors.surfaceContainer : AppColors.secondaryFixedDim,
            multi ? 0.8 : 0.4,
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(6),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageImage(path: document.coverPath, cacheWidth: 160),
                  Positioned(top: 4, left: 4, child: _KindTag(document)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de documento de Inicio (`article` con miniatura apilada y badges).
class RecentDocumentCard extends StatelessWidget {
  const RecentDocumentCard({
    super.key,
    required this.document,
    this.onTap,
    this.onMore,
  });

  final DocumentProject document;
  final VoidCallback? onTap;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final badges = documentBadges(document);
    return Pressable(
      onTap: onTap,
      onLongPress: onMore,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.xlAll,
          boxShadow: AppShadows.card,
        ),
        child: Row(
          children: [
            DocumentStackThumbnail(document),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    document.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyLg.copyWith(
                      color: AppColors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    documentMetadata(document),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.metadata.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  if (badges.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 4, children: badges),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Opciones de archivo',
              onPressed: onMore,
              icon: const Icon(Symbols.more_vert, size: 20),
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
              padding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila de documento de Archivos (miniatura 56×72, fecha en chip, compartir).
class FileDocumentTile extends StatelessWidget {
  const FileDocumentTile({
    super.key,
    required this.document,
    this.onTap,
    this.onShare,
    this.onMore,
  });

  final DocumentProject document;
  final VoidCallback? onTap;
  final VoidCallback? onShare;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final d = document;
    final meta = AppTypography.metadata.copyWith(
      color: AppColors.onSurfaceVariant,
    );
    final (IconData featIcon, String featLabel, Color featColor) = d.isSigned
        ? (Symbols.lock, 'Firmado', AppColors.tertiary)
        : d.hasOcr
        ? (Symbols.search_insights, 'OCR', AppColors.secondary)
        : (
            Symbols.pages,
            Formatters.pageCount(d.pageCount),
            AppColors.onSurfaceVariant,
          );

    return Pressable(
      onTap: onTap,
      onLongPress: onMore,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.xlAll,
          boxShadow: AppShadows.card,
        ),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 72,
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainer,
                borderRadius: AppRadius.lgAll,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageImage(path: d.coverPath, cacheWidth: 168),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: _KindTag(d, fontSize: 9),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          d.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.bodyLg.copyWith(
                            color: AppColors.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (d.isSigned) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Symbols.verified,
                          size: 16,
                          color: AppColors.secondary,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceContainer,
                          borderRadius: AppRadius.smAll,
                        ),
                        child: Text(
                          Formatters.relativeDate(d.updatedAt),
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.onSurfaceVariant,
                            fontFeatures: AppTypography.tabularFigures,
                          ),
                        ),
                      ),
                      Text('•', style: meta),
                      Text(Formatters.fileSize(d.totalSizeBytes), style: meta),
                      Text('•', style: meta),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(featIcon, size: 12, color: featColor),
                          const SizedBox(width: 2),
                          Text(
                            featLabel,
                            style: meta.copyWith(color: featColor),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _RoundIconButton(
              icon: Symbols.share,
              tooltip: 'Compartir',
              onTap: onShare,
            ),
            _RoundIconButton(
              icon: Symbols.more_vert,
              tooltip: 'Opciones de archivo',
              onTap: onMore,
            ),
          ],
        ),
      ),
    );
  }
}

/// Celda de documento para la vista en grilla.
class DocumentGridTile extends StatelessWidget {
  const DocumentGridTile({
    super.key,
    required this.document,
    this.onTap,
    this.onMore,
  });

  final DocumentProject document;
  final VoidCallback? onTap;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final d = document;
    return Pressable(
      onTap: onTap,
      onLongPress: onMore,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.xlAll,
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.surfaceContainer,
                  borderRadius: AppRadius.lgAll,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PageImage(path: d.coverPath, cacheWidth: 360),
                    Positioned(
                      left: 6,
                      top: 6,
                      child: _KindTag(d, fontSize: 9),
                    ),
                    Positioned(
                      right: 2,
                      top: 2,
                      child: _RoundIconButton(
                        icon: Symbols.more_vert,
                        tooltip: 'Opciones de archivo',
                        onTap: onMore,
                        background: AppColors.surfaceContainerLowest.withValues(
                          alpha: 0.85,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                d.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelLg.copyWith(
                  color: AppColors.onSurface,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
              child: Text(
                '${Formatters.pageCount(d.pageCount)}${Formatters.separator}${Formatters.fileSize(d.totalSizeBytes)}',
                maxLines: 1,
                style: AppTypography.metadata.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.background,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: background,
        minimumSize: const Size(32, 32),
        fixedSize: const Size(32, 32),
        padding: EdgeInsets.zero,
      ),
      icon: Icon(icon, size: 18),
    );
  }
}
