import 'dart:async';
import 'dart:math' as math;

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

/// Filtros rápidos aplicables a cualquier lista de documentos.
enum QuickFilter {
  all('Todos', Symbols.apps),
  signed('Firmados', Symbols.draw),
  ocr('Con OCR', Symbols.document_scanner),
  encrypted('Cifrados', Symbols.shield);

  const QuickFilter(this.label, this.icon);
  final String label;
  final IconData icon;

  bool matches(DocumentProject d) => switch (this) {
    QuickFilter.all => true,
    QuickFilter.signed => d.isSigned,
    QuickFilter.ocr => d.hasOcr,
    QuickFilter.encrypted => d.isEncrypted,
  };
}

Future<QuickFilter?> pickQuickFilter(
  BuildContext context,
  QuickFilter current,
) {
  return showActionSheet<QuickFilter>(
    context,
    title: 'Filtrar documentos',
    children: (sheet) => [
      for (final f in QuickFilter.values)
        SheetAction(
          icon: f.icon,
          label: f.label,
          trailing: f == current
              ? const Icon(
                  Symbols.check_circle,
                  color: AppColors.primary,
                  fill: 1,
                )
              : null,
          onTap: () => Navigator.pop(sheet, f),
        ),
    ],
  );
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({
    super.key,
    required this.onOpenCamera,
    required this.onOpenFiles,
  });

  final VoidCallback onOpenCamera;
  final VoidCallback onOpenFiles;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _tabs = ['Recientes', 'Documentos', 'PDF'];

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  String _query = '';
  int _tab = 0;
  QuickFilter _filter = QuickFilter.all;

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    setState(() => _query = '');
  }

  AsyncValue<List<DocumentProject>> _documentsForTab() {
    return switch (_tab) {
      0 => ref.watch(recentDocumentsProvider),
      1 => ref.watch(
        documentsProvider((
          folderId: null,
          onlyUnfiled: false,
          sort: DocumentSort.nameAsc,
        )),
      ),
      _ =>
        ref
            .watch(documentsProvider(allDocumentsQuery))
            .whenData((l) => l.where((d) => d.hasPdf).toList()),
    };
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      appBar: GridScanTopBar(onSearch: () => _searchFocus.requestFocus()),
      body: RefreshIndicator(
        onRefresh: () async => refreshDocumentQueries(ref),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.margin,
            AppSpacing.md,
            AppSpacing.margin,
            bottomInset + 40,
          ),
          children: [
            _SearchField(
              controller: _search,
              focusNode: _searchFocus,
              onChanged: _onQueryChanged,
              onClear: _clearSearch,
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_query.isNotEmpty)
              _SearchResults(query: _query)
            else ...[
              SegmentedPill(
                labels: _tabs,
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
              const SizedBox(height: AppSpacing.lg),
              _HeroScanCard(
                onScan: widget.onOpenCamera,
                onImport: () => importGalleryAsDocument(context, ref),
              ),
              const SizedBox(height: AppSpacing.lg),
              _FolderShortcuts(onSeeAll: widget.onOpenFiles),
              const SizedBox(height: AppSpacing.lg),
              _DocumentSection(
                title: switch (_tab) {
                  0 => 'Archivos recientes',
                  1 => 'Todos los documentos',
                  _ => 'PDF exportados',
                },
                emptyTitle: _tab == 2
                    ? 'Aún no has exportado PDFs'
                    : 'Sin documentos',
                emptyMessage: _tab == 2
                    ? 'Abre un documento y pulsa "Exportar PDF".'
                    : 'Escanea tu primer documento con el botón de cámara.',
                documents: _documentsForTab(),
                filter: _filter,
                onFilter: () async {
                  final f = await pickQuickFilter(context, _filter);
                  if (f != null) setState(() => _filter = f);
                },
                onScan: widget.onOpenCamera,
              ),
              const SizedBox(height: AppSpacing.lg),
              _StorageSnapshot(onTap: widget.onOpenFiles),
            ],
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return PillSearchField(
      controller: controller,
      focusNode: focusNode,
      hint: 'Buscar por título o texto (OCR)…',
      onChanged: onChanged,
      onClear: onClear,
    );
  }
}

/// Buscador en píldora blanca (`h-11 rounded-full` de Herramientas).
class PillSearchField extends StatelessWidget {
  const PillSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onClear,
    this.focusNode,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    const pill = OutlineInputBorder(
      borderRadius: AppRadius.pill,
      borderSide: BorderSide.none,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: AppRadius.pill,
        boxShadow: [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          style: AppTypography.bodyMd.copyWith(color: AppColors.onSurface),
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            hintStyle: AppTypography.bodyMd.copyWith(color: AppColors.outline),
            prefixIcon: const Icon(Symbols.search, size: 20),
            suffixIcon: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpiar',
                    onPressed: onClear,
                    icon: const Icon(Symbols.close, size: 18),
                  ),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: pill,
            enabledBorder: pill,
            focusedBorder: const OutlineInputBorder(
              borderRadius: AppRadius.pill,
              borderSide: BorderSide(color: AppColors.primary, width: 2),
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchResults extends ConsumerWidget {
  const _SearchResults({required this.query});
  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(documentSearchProvider(query));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Resultados',
          icon: Symbols.search_insights,
          badge: results.whenOrNull(data: (l) => CountPill('${l.length}')),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Coincidencias en títulos y texto reconocido (OCR) para "$query"',
          style: AppTypography.bodySm.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        results.when(
          loading: () => const LoadingBlock(),
          error: (e, _) => ErrorBlock(message: errorMessage(e)),
          data: (docs) => docs.isEmpty
              ? const EmptyState(
                  icon: Symbols.search_off,
                  title: 'Sin resultados',
                  message: 'Prueba con otra palabra o revisa la ortografía.',
                )
              : _DocumentList(documents: docs),
        ),
      ],
    );
  }
}

/// Control segmentado con indicador deslizante (Recientes / Documentos / PDF).
class SegmentedPill extends StatelessWidget {
  const SegmentedPill({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: AppRadius.pill,
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: AppDurations.slow,
                curve: Curves.easeOut,
                left: index * w,
                top: 0,
                bottom: 0,
                width: w,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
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
              ),
              Row(
                children: [
                  for (final (i, label) in labels.indexed)
                    Expanded(
                      child: Semantics(
                        selected: i == index,
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(i),
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: AppDurations.medium,
                              style: AppTypography.labelLg.copyWith(
                                color: i == index
                                    ? AppColors.onPrimary
                                    : AppColors.onSurfaceVariant,
                                fontWeight: i == index
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                              child: Text(label),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeroScanCard extends StatelessWidget {
  const _HeroScanCard({required this.onScan, required this.onImport});

  final VoidCallback onScan;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final glass = AppColors.surfaceContainerLowest.withValues(alpha: 0.2);
    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: AppRadius.xlAll,
        boxShadow: AppShadows.hero,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -32,
            bottom: -40,
            child: Transform.rotate(
              angle: 12 * math.pi / 180,
              child: Opacity(
                opacity: 0.15,
                child: CustomPaint(
                  size: const Size(208, 208),
                  painter: _DocWatermarkPainter(),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: glass,
                        borderRadius: AppRadius.pill,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Symbols.auto_awesome,
                            size: 15,
                            color: AppColors.secondaryFixed,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'DETECCIÓN IA 4K',
                            style: AppTypography.labelSm.copyWith(
                              color: AppColors.onPrimary,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.secondaryFixedDim,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Auto-enfoque',
                      style: AppTypography.labelSm.copyWith(
                        color: AppColors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Escanear nuevo documento',
                  style: AppTypography.headlineLg.copyWith(
                    color: AppColors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 24),
                  child: Text(
                    'Corrección de perspectiva instantánea, mejora por lotes y OCR automático ultrarrápido.',
                    style: AppTypography.bodyMd.copyWith(
                      color: AppColors.onPrimaryContainer.withValues(
                        alpha: 0.9,
                      ),
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md + AppSpacing.xs),
                Row(
                  children: [
                    Pressable(
                      onTap: onScan,
                      semanticLabel: 'Escanear',
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 10, 20, 10),
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceContainerLowest,
                          borderRadius: AppRadius.lgAll,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x2E000000),
                              blurRadius: 20,
                              offset: Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const IconBox(
                              icon: Symbols.add_a_photo,
                              background: AppColors.primaryContainer,
                              foreground: AppColors.onPrimary,
                              size: 28,
                              iconSize: 18,
                              radius: AppRadius.md,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '+ Escanear',
                              style: AppTypography.labelLg.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Pressable(
                      onTap: onImport,
                      semanticLabel: 'Importar archivo',
                      child: IconBox(
                        icon: Symbols.upload_file,
                        background: glass,
                        foreground: AppColors.onPrimary,
                        size: 48,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DocWatermarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 200;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s;
    final fill = Paint()..color = Colors.white.withValues(alpha: 0.2);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(
          25 * s,
          20 * s,
          135 * s,
          170 * s,
          Radius.circular(8 * s),
        ),
        stroke,
      )
      ..drawRRect(
        RRect.fromLTRBR(
          50 * s,
          35 * s,
          160 * s,
          185 * s,
          Radius.circular(8 * s),
        ),
        fill,
      )
      ..drawRRect(
        RRect.fromLTRBR(
          50 * s,
          35 * s,
          160 * s,
          185 * s,
          Radius.circular(8 * s),
        ),
        stroke,
      );
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = 4 * s
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(70 * s, 70 * s), Offset(135 * s, 70 * s), line)
      ..drawLine(Offset(70 * s, 95 * s), Offset(125 * s, 95 * s), line)
      ..drawLine(Offset(70 * s, 120 * s), Offset(110 * s, 120 * s), line)
      ..drawCircle(
        Offset(140 * s, 150 * s),
        16 * s,
        stroke..strokeWidth = 3 * s,
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _FolderShortcuts extends ConsumerWidget {
  const _FolderShortcuts({required this.onSeeAll});
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(foldersProvider(null)).value ?? const [];
    if (folders.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Carpetas',
          icon: Symbols.folder_copy,
          trailing: TextButton(
            onPressed: onSeeAll,
            child: const Text('Ver todas'),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(vertical: 5),
            itemCount: folders.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
            itemBuilder: (context, i) => FolderChip(
              folder: folders[i],
              onTap: () => openFolder(context, ref, folders[i]),
            ),
          ),
        ),
      ],
    );
  }
}

class _DocumentSection extends ConsumerWidget {
  const _DocumentSection({
    required this.title,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.documents,
    required this.filter,
    required this.onFilter,
    required this.onScan,
  });

  final String title;
  final String emptyTitle;
  final String emptyMessage;
  final AsyncValue<List<DocumentProject>> documents;
  final QuickFilter filter;
  final VoidCallback onFilter;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filtered = documents.whenData(
      (l) => l.where(filter.matches).toList(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: title,
          badge: filtered.whenOrNull(data: (l) => CountPill('${l.length}')),
          trailing: PillButton(
            label: filter == QuickFilter.all ? 'Filtros' : filter.label,
            icon: Symbols.tune,
            background: filter == QuickFilter.all
                ? AppColors.surfaceContainerLow
                : AppColors.tonalBlue,
            foreground: filter == QuickFilter.all
                ? AppColors.onSurfaceVariant
                : AppColors.brandBlue,
            onTap: onFilter,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        filtered.when(
          loading: () => const LoadingBlock(),
          error: (e, _) => ErrorBlock(message: errorMessage(e)),
          data: (docs) => docs.isEmpty
              ? EmptyState(
                  icon: Symbols.document_scanner,
                  title: filter == QuickFilter.all
                      ? emptyTitle
                      : 'Nada con "${filter.label}"',
                  message: filter == QuickFilter.all
                      ? emptyMessage
                      : 'Cambia el filtro para ver más documentos.',
                  action: filter == QuickFilter.all
                      ? FilledButton.icon(
                          onPressed: onScan,
                          icon: const Icon(Symbols.add_a_photo, size: 18),
                          label: const Text('Escanear'),
                        )
                      : null,
                )
              : _DocumentList(documents: docs),
        ),
      ],
    );
  }
}

class _DocumentList extends ConsumerWidget {
  const _DocumentList({required this.documents});
  final List<DocumentProject> documents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        for (final d in documents)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: RecentDocumentCard(
              document: d,
              onTap: () => openDocument(context, d),
              onMore: () => showDocumentActionsSheet(context, ref, d),
            ),
          ),
      ],
    );
  }
}

class _StorageSnapshot extends ConsumerWidget {
  const _StorageSnapshot({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(documentsProvider(allDocumentsQuery)).value;
    if (docs == null || docs.isEmpty) return const SizedBox.shrink();
    final total = docs.fold<int>(0, (s, d) => s + d.totalSizeBytes);
    final organized = docs.where((d) => !d.isUnfiled).length / docs.length;
    return Pressable(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: AppRadius.xlAll,
        ),
        child: Row(
          children: [
            const IconBox(
              icon: Symbols.hard_drive_2,
              background: AppColors.surfaceContainerLowest,
              foreground: AppColors.primary,
              iconSize: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Almacenamiento local', style: AppTypography.labelLg),
                  Text(
                    '${Formatters.fileSize(total)} en ${docs.length} documentos • '
                    '${(organized * 100).round()}% organizado',
                    style: AppTypography.metadata.copyWith(
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 64,
              height: 8,
              child: ClipRRect(
                borderRadius: AppRadius.pill,
                child: LinearProgressIndicator(
                  value: organized,
                  color: AppColors.primary,
                  backgroundColor: AppColors.surfaceContainerHigh,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
