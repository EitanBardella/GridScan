import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../domain/domain.dart';
import '../providers/document_providers.dart';
import '../providers/folder_providers.dart';
import '../widgets/app_bars.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/document_widgets.dart';
import '../widgets/feedback.dart';
import '../widgets/folder_card.dart';
import 'home_screen.dart';
import 'pdf_viewer_screen.dart';

/// Pestaña Archivos: explorador de la raíz.
class FilesScreen extends StatelessWidget {
  const FilesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      appBar: GridScanTopBar(),
      body: FolderExplorer(folderId: null),
    );
  }
}

extension on DocumentSort {
  String get label => switch (this) {
    DocumentSort.updatedDesc => 'Recientes',
    DocumentSort.updatedAsc => 'Antiguos',
    DocumentSort.nameAsc => 'Nombre A-Z',
    DocumentSort.nameDesc => 'Nombre Z-A',
    DocumentSort.sizeDesc => 'Tamaño',
  };
}

/// Explorador reutilizable: raíz (`folderId == null`) o una carpeta concreta.
class FolderExplorer extends ConsumerStatefulWidget {
  const FolderExplorer({super.key, required this.folderId});

  final String? folderId;

  @override
  ConsumerState<FolderExplorer> createState() => _FolderExplorerState();
}

class _FolderExplorerState extends ConsumerState<FolderExplorer> {
  DocumentSort _sort = DocumentSort.updatedDesc;
  QuickFilter _filter = QuickFilter.all;
  bool _grid = false;

  bool get _isRoot => widget.folderId == null;

  DocumentQuery get _query =>
      (folderId: widget.folderId, onlyUnfiled: _isRoot, sort: _sort);

  @override
  Widget build(BuildContext context) {
    final folders = ref.watch(foldersProvider(widget.folderId));
    final documents = ref
        .watch(documentsProvider(_query))
        .whenData((l) => l.where(_filter.matches).toList());
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return RefreshIndicator(
      onRefresh: () async => refreshDocumentQueries(ref),
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.margin,
              AppSpacing.sm,
              AppSpacing.margin,
              0,
            ),
            sliver: SliverList.list(
              children: [
                if (_isRoot) _rootHeader(),
                const SizedBox(height: AppSpacing.sm),
                _toolbar(),
                if (_isRoot) ...[
                  const SizedBox(height: AppSpacing.lg),
                  const _StorageCard(),
                ],
                const SizedBox(height: AppSpacing.lg),
                ..._foldersSection(folders),
                SectionHeader(
                  title: _isRoot ? 'Sin clasificar' : 'Documentos',
                  icon: _isRoot
                      ? Symbols.mark_email_unread
                      : Symbols.description,
                  badge: documents.whenOrNull(
                    data: (l) => CountPill('${l.length}'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
          ..._documentsSlivers(documents),
          SliverToBoxAdapter(child: SizedBox(height: bottomInset + 40)),
        ],
      ),
    );
  }

  Widget _rootHeader() {
    final total = ref.watch(documentsProvider(allDocumentsQuery)).value?.length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          'Archivos',
          style: AppTypography.displaySmMobile.copyWith(
            color: AppColors.onSurface,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        if (total != null)
          CountPill('$total docs', foreground: AppColors.onPrimaryFixed),
        const Spacer(),
        GradientButton(
          label: 'Nueva carpeta',
          icon: Symbols.create_new_folder,
          onTap: () => createFolder(context, ref),
        ),
      ],
    );
  }

  Widget _toolbar() {
    return Row(
      children: [
        PopupMenuButton<DocumentSort>(
          tooltip: 'Ordenar',
          initialValue: _sort,
          onSelected: (s) => setState(() => _sort = s),
          itemBuilder: (_) => [
            for (final s in DocumentSort.values)
              PopupMenuItem(value: s, child: Text(s.label)),
          ],
          child: IgnorePointer(
            child: PillButton(
              label: _sort.label,
              icon: Symbols.swap_vert,
              iconColor: AppColors.primary,
              trailingIcon: Symbols.arrow_drop_down,
              background: AppColors.surfaceContainerHigh,
              foreground: AppColors.onSurface,
              onTap: () {},
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        PillButton(
          label: _filter == QuickFilter.all ? 'Filtros' : _filter.label,
          icon: Symbols.filter_list,
          background: _filter == QuickFilter.all
              ? AppColors.surfaceContainer
              : AppColors.tonalBlue,
          foreground: _filter == QuickFilter.all
              ? AppColors.onSurfaceVariant
              : AppColors.brandBlue,
          onTap: () async {
            final f = await pickQuickFilter(context, _filter);
            if (f != null) setState(() => _filter = f);
          },
        ),
        const Spacer(),
        // Explorador raíz: abrir cualquier PDF del dispositivo en el lector.
        if (_isRoot) ...[
          IconButton(
            tooltip: 'Abrir PDF',
            onPressed: () => openExternalPdf(context, ref),
            icon: const Icon(Symbols.file_open, color: AppColors.primary),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        if (!_isRoot) ...[
          IconButton(
            tooltip: 'Nueva subcarpeta',
            onPressed: () =>
                createFolder(context, ref, parentId: widget.folderId),
            icon: const Icon(
              Symbols.create_new_folder,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
        Container(
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(
            color: AppColors.surfaceContainerHigh,
            borderRadius: AppRadius.lgAll,
          ),
          child: Row(
            children: [
              _viewToggle(
                Symbols.grid_view,
                'Vista de grilla',
                _grid,
                () => setState(() => _grid = true),
              ),
              _viewToggle(
                Symbols.view_agenda,
                'Vista de lista',
                !_grid,
                () => setState(() => _grid = false),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _viewToggle(
    IconData icon,
    String label,
    bool selected,
    VoidCallback onTap,
  ) {
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.medium,
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.surfaceContainerLowest
                : Colors.transparent,
            borderRadius: AppRadius.mdAll,
            boxShadow: selected
                ? const [BoxShadow(color: Color(0x14000000), blurRadius: 2)]
                : null,
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected ? AppColors.primary : AppColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  List<Widget> _foldersSection(AsyncValue<List<DocumentFolder>> folders) {
    final list = folders.value ?? const <DocumentFolder>[];
    if (folders.isLoading && list.isEmpty) {
      return const [LoadingBlock(height: 120)];
    }
    if (folders.hasError) {
      return [
        ErrorBlock(message: errorMessage(folders.error!)),
        const SizedBox(height: 24),
      ];
    }
    if (list.isEmpty && !_isRoot) return const [];
    return [
      SectionHeader(
        title: _isRoot ? 'Carpetas Clave' : 'Subcarpetas',
        icon: Symbols.folder_copy,
        trailing: Text(
          list.length == 1 ? '1 grupo' : '${list.length} grupos',
          style: AppTypography.labelSm.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      if (list.isEmpty)
        EmptyState(
          icon: Symbols.create_new_folder,
          title: 'Organiza con carpetas',
          message: 'Agrupa facturas, apuntes o trámites.',
          action: OutlinedButton(
            onPressed: () => createFolder(context, ref),
            child: const Text('Crear carpeta'),
          ),
        )
      else
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          itemCount: list.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: AppSpacing.md,
            crossAxisSpacing: AppSpacing.md,
            mainAxisExtent: FolderCard.height,
          ),
          itemBuilder: (context, i) => FolderCard(
            folder: list[i],
            onTap: () => openFolder(context, ref, list[i]),
            onMore: () => showFolderActionsSheet(context, ref, list[i]),
          ),
        ),
      const SizedBox(height: AppSpacing.lg),
    ];
  }

  List<Widget> _documentsSlivers(AsyncValue<List<DocumentProject>> documents) {
    const pad = EdgeInsets.symmetric(horizontal: AppSpacing.margin);
    return [
      documents.when(
        loading: () => const SliverToBoxAdapter(child: LoadingBlock()),
        error: (e, _) => SliverPadding(
          padding: pad,
          sliver: SliverToBoxAdapter(
            child: ErrorBlock(message: errorMessage(e)),
          ),
        ),
        data: (docs) {
          if (docs.isEmpty) {
            return SliverPadding(
              padding: pad,
              sliver: SliverToBoxAdapter(
                child: EmptyState(
                  icon: _isRoot ? Symbols.task_alt : Symbols.folder_open,
                  title: _isRoot ? 'Todo organizado' : 'Carpeta vacía',
                  message: _isRoot
                      ? 'No hay documentos sin carpeta.'
                      : 'Mueve documentos aquí desde su menú "Mover a carpeta".',
                ),
              ),
            );
          }
          if (_grid) {
            return SliverPadding(
              padding: pad,
              sliver: SliverGrid.builder(
                itemCount: docs.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                  childAspectRatio: 0.68,
                ),
                itemBuilder: (context, i) => DocumentGridTile(
                  document: docs[i],
                  onTap: () => openDocument(context, docs[i]),
                  onMore: () => showDocumentActionsSheet(context, ref, docs[i]),
                ),
              ),
            );
          }
          return SliverPadding(
            padding: pad,
            sliver: SliverList.separated(
              itemCount: docs.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, i) => FileDocumentTile(
                document: docs[i],
                onTap: () => openDocument(context, docs[i]),
                onShare: () => shareDocument(context, ref, docs[i]),
                onMore: () => showDocumentActionsSheet(context, ref, docs[i]),
              ),
            ),
          );
        },
      ),
    ];
  }
}

/// Tarjeta "Almacenamiento Local" con barra degradada y leyenda.
class _StorageCard extends ConsumerWidget {
  const _StorageCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs =
        ref.watch(documentsProvider(allDocumentsQuery)).value ?? const [];
    final total = docs.fold<int>(0, (s, d) => s + d.totalSizeBytes);
    final filed = docs
        .where((d) => !d.isUnfiled)
        .fold<int>(0, (s, d) => s + d.totalSizeBytes);
    final pages = docs.fold<int>(0, (s, d) => s + d.pageCount);
    final ratio = total == 0 ? 0.0 : filed / total;

    Widget legend(Color c, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: AppTypography.labelSm.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: AppRadius.xlAll,
        boxShadow: AppShadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBox(
                icon: Symbols.hard_drive_2,
                background: AppColors.surfaceContainerLow,
                foreground: AppColors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ALMACENAMIENTO LOCAL',
                      style: AppTypography.labelSm.copyWith(
                        color: AppColors.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      Formatters.fileSize(total),
                      style: AppTypography.headlineSm.copyWith(
                        color: AppColors.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${Formatters.pageCount(pages)} • ${docs.length} docs',
                      style: AppTypography.metadata.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final r = await ref
                      .read(documentActionsProvider)
                      .cleanOrphanFiles();
                  if (!context.mounted) return;
                  if (r.valueOrNull case final res?) {
                    showAppSnack(
                      context,
                      res.deletedFiles == 0
                          ? 'Todo optimizado: no hay archivos huérfanos'
                          : 'Liberados ${Formatters.fileSize(res.freedBytes)} (${res.deletedFiles} archivos)',
                      icon: Symbols.auto_fix_high,
                    );
                  } else {
                    showResult(context, r);
                  }
                },
                iconAlignment: IconAlignment.end,
                icon: const Icon(Symbols.auto_fix_high, size: 14),
                label: const Text('Optimizar'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          ClipRRect(
            borderRadius: AppRadius.pill,
            child: SizedBox(
              height: 10,
              child: Stack(
                children: [
                  const Positioned.fill(
                    child: ColoredBox(color: AppColors.surfaceContainerHighest),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      heightFactor: 1,
                      widthFactor: total == 0
                          ? 0
                          : (ratio == 0 ? 1.0 : ratio.clamp(0.04, 1.0)),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: AppRadius.pill,
                          gradient: LinearGradient(
                            colors: ratio == 0
                                ? const [
                                    AppColors.secondaryContainer,
                                    AppColors.secondaryFixedDim,
                                  ]
                                : const [
                                    AppColors.primary,
                                    AppColors.primaryContainer,
                                    AppColors.secondaryContainer,
                                  ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              legend(
                AppColors.primary,
                'En carpetas (${Formatters.fileSize(filed)})',
              ),
              legend(
                AppColors.secondaryContainer,
                'Sin clasificar (${Formatters.fileSize(total - filed)})',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
