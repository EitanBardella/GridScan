import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/app_bars.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import 'home_screen.dart' show PillSearchField;
import 'pdf_tools_flows.dart';
import 'pdf_viewer_screen.dart';

/// Disposición del catálogo de herramientas.
enum ToolsLayout {
  list('Vista de lista', Symbols.view_agenda, 1),
  grid2('Cuadrícula de 2 columnas', Symbols.grid_view, 2),
  grid3('Cuadrícula de 3 columnas', Symbols.apps, 3);

  const ToolsLayout(this.label, this.icon, this.columns);

  final String label;
  final IconData icon;
  final int columns;
}

/// Herramienta del catálogo: todas están implementadas.
class _Tool {
  const _Tool(this.name, this.description, this.icon, this.bg, this.fg, this.run);

  final String name;
  final String description;
  final IconData icon;
  final Color bg;
  final Color fg;
  final void Function(BuildContext context, WidgetRef ref, ToolsScreen screen) run;
}

final _tools = <_Tool>[
  const _Tool(
    'Lector PDF',
    'Abre, amplía y comparte cualquier PDF',
    Symbols.menu_book,
    AppColors.tertiaryFixed,
    AppColors.tertiary,
    _reader,
  ),
  _Tool(
    'Extraer Texto (OCR)',
    'Reconoce el texto de una página escaneada',
    Symbols.text_fields,
    AppColors.secondaryFixed,
    AppColors.secondary,
    (c, r, _) => runOcrTool(c, r),
  ),
  _Tool(
    'DNI / Tarjetas',
    'Ambas caras en una sola página A4',
    Symbols.badge,
    AppColors.primaryFixed,
    AppColors.primary,
    (_, _, s) => s.onOpenCamera(CaptureMode.idCard),
  ),
  const _Tool(
    'Unir PDF',
    'Combina varios archivos en uno solo',
    Symbols.call_merge,
    AppColors.primaryFixed,
    AppColors.primary,
    _merge,
  ),
  const _Tool(
    'Dividir PDF',
    'Extrae páginas o intervalos',
    Symbols.call_split,
    AppColors.surfaceContainer,
    AppColors.onSurfaceVariant,
    _split,
  ),
  const _Tool(
    'Reordenar Páginas',
    'Mueve, gira o elimina páginas',
    Symbols.reorder,
    AppColors.surfaceContainer,
    AppColors.onSurfaceVariant,
    _reorder,
  ),
  const _Tool(
    'Comprimir PDF',
    'Reduce el tamaño del archivo',
    Symbols.compress,
    AppColors.secondaryFixed,
    AppColors.onSecondaryFixed,
    _compress,
  ),
  const _Tool(
    'Proteger PDF',
    'Cifra con contraseña',
    Symbols.enhanced_encryption,
    AppColors.tertiaryFixed,
    AppColors.tertiary,
    _protect,
  ),
  const _Tool(
    'Firmar PDF',
    'Añade tu firma manuscrita',
    Symbols.draw,
    AppColors.primaryFixed,
    AppColors.primary,
    _sign,
  ),
  _Tool(
    'Imagen a PDF',
    'Convierte fotos JPG / PNG en PDF',
    Symbols.image,
    AppColors.secondaryFixed,
    AppColors.secondary,
    (c, r, _) => importGalleryAsDocument(c, r, exportPdf: true),
  ),
  const _Tool(
    'PDF a JPG',
    'Exporta cada página como imagen',
    Symbols.photo_library,
    AppColors.surfaceContainerHigh,
    AppColors.onSurface,
    _toJpg,
  ),
];

void _reader(BuildContext c, WidgetRef r, ToolsScreen _) => runPdfReaderTool(c, r);
void _merge(BuildContext c, WidgetRef r, ToolsScreen _) => runMergeTool(c, r);
void _split(BuildContext c, WidgetRef r, ToolsScreen _) => runSplitTool(c, r);
void _reorder(BuildContext c, WidgetRef r, ToolsScreen _) => runReorderTool(c, r);
void _compress(BuildContext c, WidgetRef r, ToolsScreen _) => runCompressTool(c, r);
void _protect(BuildContext c, WidgetRef r, ToolsScreen _) => runProtectTool(c, r);
void _sign(BuildContext c, WidgetRef r, ToolsScreen _) => runSignPdfTool(c, r);
void _toJpg(BuildContext c, WidgetRef r, ToolsScreen _) => runPdfToJpgTool(c, r);

class ToolsScreen extends ConsumerStatefulWidget {
  const ToolsScreen({super.key, required this.onOpenCamera});

  final ValueChanged<CaptureMode> onOpenCamera;

  @override
  ConsumerState<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends ConsumerState<ToolsScreen> {
  final _search = TextEditingController();
  String _query = '';
  ToolsLayout _layout = ToolsLayout.list;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final q = _query.toLowerCase();
    final visible = [
      for (final t in _tools)
        if (q.isEmpty || t.name.toLowerCase().contains(q) || t.description.toLowerCase().contains(q)) t,
    ];
    const pad = EdgeInsets.symmetric(horizontal: AppSpacing.margin);

    return Scaffold(
      appBar: const GridScanTopBar(),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.margin, AppSpacing.sm, AppSpacing.margin, 0),
            sliver: SliverList.list(
              children: [
                Row(
                  children: [
                    Text(
                      'Herramientas',
                      style: AppTypography.headlineLg.copyWith(color: AppColors.onSurface),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    CountPill(
                      '${_tools.length}',
                      background: AppColors.secondaryContainer,
                      foreground: AppColors.onSecondaryContainer,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: PillSearchField(
                        controller: _search,
                        hint: 'Buscar herramientas...',
                        onChanged: (v) => setState(() => _query = v.trim()),
                        onClear: () => setState(() {
                          _search.clear();
                          _query = '';
                        }),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _LayoutSelector(
                      value: _layout,
                      onChanged: (l) => setState(() => _layout = l),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.lg),
                if (visible.isEmpty)
                  const EmptyState(
                    icon: Symbols.search_off,
                    title: 'Sin coincidencias',
                    message: 'No hay herramientas con ese nombre.',
                  ),
              ],
            ),
          ),
          SliverPadding(
            padding: pad,
            sliver: _layout == ToolsLayout.list
                ? SliverList.separated(
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.xs),
                    itemBuilder: (context, i) => _ToolCard(
                      tool: visible[i],
                      layout: _layout,
                      onTap: () => visible[i].run(context, ref, widget),
                    ),
                  )
                : SliverGrid.builder(
                    itemCount: visible.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: _layout.columns,
                      mainAxisSpacing: AppSpacing.sm,
                      crossAxisSpacing: AppSpacing.sm,
                      mainAxisExtent: _layout == ToolsLayout.grid2 ? 150 : 124,
                    ),
                    itemBuilder: (context, i) => _ToolCard(
                      tool: visible[i],
                      layout: _layout,
                      onTap: () => visible[i].run(context, ref, widget),
                    ),
                  ),
          ),
          SliverToBoxAdapter(child: SizedBox(height: bottomInset + 40)),
        ],
      ),
    );
  }
}

/// Selector segmentado Lista / 2 columnas / 3 columnas.
class _LayoutSelector extends StatelessWidget {
  const _LayoutSelector({required this.value, required this.onChanged});

  final ToolsLayout value;
  final ValueChanged<ToolsLayout> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: AppRadius.lgAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final l in ToolsLayout.values)
            Semantics(
              label: l.label,
              selected: l == value,
              button: true,
              excludeSemantics: true,
              child: Tooltip(
                message: l.label,
                child: GestureDetector(
                  onTap: () => onChanged(l),
                  child: AnimatedContainer(
                    duration: AppDurations.medium,
                    width: 34,
                    height: 32,
                    decoration: BoxDecoration(
                      color: l == value ? AppColors.surfaceContainerLowest : Colors.transparent,
                      borderRadius: AppRadius.mdAll,
                      boxShadow: l == value
                          ? const [BoxShadow(color: Color(0x14000000), blurRadius: 2)]
                          : null,
                    ),
                    child: Icon(
                      l.icon,
                      size: 18,
                      color: l == value ? AppColors.primary : AppColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tarjeta común a las tres vistas: misma superficie, sombra e icono.
class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool, required this.layout, required this.onTap});

  final _Tool tool;
  final ToolsLayout layout;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tool;
    final name = Text(
      t.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: layout == ToolsLayout.grid3 ? TextAlign.center : TextAlign.start,
      style: (layout == ToolsLayout.grid3 ? AppTypography.labelMd : AppTypography.labelLg).copyWith(
        color: AppColors.onSurface,
        fontWeight: FontWeight.w600,
      ),
    );
    final description = Text(
      t.description,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
    );

    final Widget content = switch (layout) {
      ToolsLayout.list => Row(
          children: [
            IconBox(icon: t.icon, background: t.bg, foreground: t.fg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [name, const SizedBox(height: 2), description],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Symbols.navigate_next, size: 20, color: AppColors.outline),
          ],
        ),
      ToolsLayout.grid2 => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconBox(icon: t.icon, background: t.bg, foreground: t.fg),
            const SizedBox(height: 10),
            name,
            const SizedBox(height: 2),
            Expanded(child: description),
          ],
        ),
      ToolsLayout.grid3 => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconBox(icon: t.icon, background: t.bg, foreground: t.fg, size: 44),
            const SizedBox(height: 8),
            name,
          ],
        ),
    };

    return Pressable(
      onTap: onTap,
      scale: 0.98,
      semanticLabel: t.name,
      child: Container(
        padding: EdgeInsets.all(layout == ToolsLayout.grid3 ? 10 : 14),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: AppRadius.xlAll,
          boxShadow: [
            BoxShadow(color: Color(0x0A0F172A), blurRadius: 12, offset: Offset(0, 3)),
          ],
        ),
        child: content,
      ),
    );
  }
}
