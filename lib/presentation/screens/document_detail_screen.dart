import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/failures.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../domain/domain.dart';
import '../providers/document_providers.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/document_widgets.dart';
import '../widgets/feedback.dart';
import '../widgets/smart_actions.dart';
import 'camera_screen.dart';
import 'page_editor_screen.dart';

/// Detalle de documento: páginas reordenables (solo miniaturas). Tocar una
/// página abre su editor dedicado.
class DocumentDetailScreen extends ConsumerStatefulWidget {
  const DocumentDetailScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<DocumentDetailScreen> createState() =>
      _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends ConsumerState<DocumentDetailScreen> {
  /// Orden optimista mientras se persiste un arrastre.
  List<ScannedPage>? _optimistic;

  DocumentActions get _actions => ref.read(documentActionsProvider);

  Future<void> _reorder(
    List<ScannedPage> pages,
    int oldIndex,
    int newIndex,
  ) async {
    // onReorderItem ya entrega newIndex ajustado tras retirar el elemento.
    if (newIndex == oldIndex) return;
    final next = [...pages];
    next.insert(newIndex, next.removeAt(oldIndex));
    setState(() => _optimistic = next);

    final result = await _actions.reorderPages(widget.documentId, [
      for (final p in next) p.id,
    ]);
    if (!mounted) return;
    if (result.isSuccess) {
      // Espera a que la consulta refrescada refleje el nuevo orden.
      try {
        await ref.read(documentProvider(widget.documentId).future);
      } catch (_) {
        // El error se mostrará en el propio build.
      }
    } else {
      showResult(context, result);
    }
    if (mounted) setState(() => _optimistic = null);
  }

  Future<void> _deletePage(ScannedPage page, int number) async {
    final ok = await showConfirmDialog(
      context,
      title: '¿Eliminar página $number?',
      message: 'La imagen se borrará del dispositivo.',
    );
    if (!ok || !mounted) return;
    final r = await _actions.deletePage(page.id);
    if (mounted) showResult(context, r, success: 'Página eliminada');
  }

  Future<void> _addPages() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CameraScreen(
          initialMode: CaptureMode.batch,
          targetDocumentId: widget.documentId,
        ),
      ),
    );
  }

  void _openPage(ScannedPage page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PageEditorScreen(
          documentId: widget.documentId,
          initialPageId: page.id,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = ref.watch(documentProvider(widget.documentId));
    final d = doc.value;

    if (doc.hasError && d == null) {
      final notFound = doc.error is NotFoundFailure;
      return Scaffold(
        appBar: AppBar(),
        body: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: notFound
              ? const EmptyState(
                  icon: Symbols.delete,
                  title: 'Documento no disponible',
                  message: 'Puede que se haya eliminado.',
                )
              : ErrorBlock(
                  message: errorMessage(doc.error!),
                  onRetry: () =>
                      ref.invalidate(documentProvider(widget.documentId)),
                ),
        ),
      );
    }
    if (d == null) {
      return Scaffold(appBar: AppBar(), body: const LoadingBlock());
    }

    final pages = _optimistic ?? d.pages;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: () => renameDocument(context, ref, d),
          borderRadius: AppRadius.mdAll,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  documentMetadata(d),
                  style: AppTypography.metadata.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Renombrar',
            onPressed: () => renameDocument(context, ref, d),
            icon: const Icon(Symbols.edit),
          ),
          IconButton(
            tooltip: 'Más opciones',
            onPressed: () => showDocumentActionsSheet(
              context,
              ref,
              d,
              showOpen: false,
              onDeleted: () {
                if (mounted) Navigator.of(context).maybePop();
              },
            ),
            icon: const Icon(Symbols.more_vert),
          ),
        ],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.margin,
          AppSpacing.sm,
          AppSpacing.margin,
          AppSpacing.lg,
        ),
        buildDefaultDragHandles: false,
        header: _InfoHeader(document: d),
        footer: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: _AddPageButton(onTap: _addPages),
        ),
        itemCount: pages.length,
        onReorderItem: (o, n) => _reorder(pages, o, n),
        proxyDecorator: (child, _, anim) => AnimatedBuilder(
          animation: anim,
          builder: (_, c) =>
              Transform.scale(scale: 1 + 0.03 * anim.value, child: c),
          child: child,
        ),
        itemBuilder: (context, i) {
          final page = pages[i];
          return Padding(
            key: ValueKey(page.id),
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _PageTile(
              page: page,
              index: i,
              onOpen: () => _openPage(page),
              onDelete: () => _deletePage(page, i + 1),
            ),
          );
        },
      ),
      bottomNavigationBar: EditorToolbar(
        enabled: pages.isNotEmpty,
        tools: [
          EditorTool(Symbols.share, 'Compartir', () => shareDocument(context, ref, d)),
          EditorTool(
            Symbols.picture_as_pdf,
            'Exportar',
            () => exportDocument(context, ref, d),
            primary: true,
            semanticLabel: 'Exportar PDF',
          ),
        ],
      ),
    );
  }
}

class _InfoHeader extends StatelessWidget {
  const _InfoHeader({required this.document});
  final DocumentProject document;

  @override
  Widget build(BuildContext context) {
    final d = document;
    final kind = documentKindTag(d);
    Widget stat(IconData icon, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTypography.metadata.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.xlAll,
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StatusBadge(
                  label: d.kind.label,
                  icon: Symbols.description,
                  foreground: kind.fg,
                  background: kind.bg,
                ),
                ...documentBadges(d),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                stat(Symbols.pages, Formatters.pageCount(d.pageCount)),
                stat(
                  Symbols.hard_drive_2,
                  Formatters.fileSize(d.totalSizeBytes),
                ),
                stat(
                  Symbols.calendar_today,
                  'Creado ${Formatters.relativeDate(d.createdAt)}',
                ),
              ],
            ),
            // Datos detectados por OCR en cualquier página (CBU, email…).
            SmartActionsBar(
              text: [for (final p in d.pages) if (p.hasOcr) p.ocrText!].join('\n'),
              title: 'Acciones rápidas',
              padding: const EdgeInsets.only(top: 12),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Symbols.drag_indicator,
                  size: 14,
                  color: AppColors.outline,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'Arrastra desde el asa para reordenar. Toca una página para editarla.',
                    style: AppTypography.bodySm.copyWith(
                      color: AppColors.outline,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Fila de página: solo la miniatura (decodificada a ~200 px); tocarla abre
/// el editor de la página.
class _PageTile extends StatelessWidget {
  const _PageTile({
    required this.page,
    required this.index,
    required this.onOpen,
    required this.onDelete,
  });

  final ScannedPage page;
  final int index;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainerLowest,
      borderRadius: AppRadius.xlAll,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Semantics(
          button: true,
          label: 'Editar página ${index + 1}',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: const SizedBox(
                    width: 36,
                    height: 72,
                    child: Icon(Symbols.drag_indicator, color: AppColors.outline),
                  ),
                ),
                Container(
                  width: 64,
                  height: 88,
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceContainer,
                    borderRadius: AppRadius.smAll,
                  ),
                  clipBehavior: Clip.antiAlias,
                  // Nunca el archivo completo: la miniatura ya viene reducida.
                  child: page.thumbnailPath == null
                      ? const PaperSketch()
                      : PageImage(path: page.thumbnailPath, cacheWidth: 192),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Página ${index + 1}',
                        style: AppTypography.labelLg.copyWith(color: AppColors.onSurface),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          StatusBadge(
                            label: page.filter.label,
                            icon: filterIcon(page.filter),
                            foreground: AppColors.primary,
                            background: AppColors.primaryFixed,
                          ),
                          if (page.hasOcr)
                            const StatusBadge(
                              label: 'OCR',
                              icon: Symbols.text_fields,
                              foreground: AppColors.badgeOcrFg,
                              background: AppColors.badgeOcrBg,
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        Formatters.fileSize(page.fileSizeBytes),
                        style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Eliminar página ${index + 1}',
                  onPressed: onDelete,
                  icon: const Icon(Symbols.delete, size: 20, color: AppColors.error),
                ),
                const Icon(Symbols.chevron_right, color: AppColors.outline),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddPageButton extends StatelessWidget {
  const _AddPageButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: 'Agregar página',
      child: Container(
        height: 64,
        decoration: BoxDecoration(
          color: AppColors.tonalBlue,
          borderRadius: AppRadius.xlAll,
          border: Border.all(color: AppColors.primaryFixedDim, width: 1.5),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Symbols.add_a_photo,
              color: AppColors.brandBlue,
              size: 22,
            ),
            const SizedBox(width: 8),
            Text(
              'Agregar página',
              style: AppTypography.labelLg.copyWith(color: AppColors.brandBlue),
            ),
          ],
        ),
      ),
    );
  }
}
