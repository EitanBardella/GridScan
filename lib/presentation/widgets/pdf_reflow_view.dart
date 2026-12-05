import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/domain.dart';
import 'feedback.dart';

/// Color de fondo de los subrayados (rotulador amarillo).
const Color kHighlightColor = Color(0x80FFE066);

/// Modo Lectura (Reflow) del lector PDF: el texto nativo de la página
/// adaptado al ancho del móvil, con tamaño de letra ajustable, selección
/// para subrayar (con o sin nota) y OCR para páginas escaneadas.
class PdfReflowView extends StatelessWidget {
  const PdfReflowView({
    super.key,
    required this.pageIndex,
    required this.pageCount,
    required this.texts,
    required this.ocrTexts,
    required this.highlights,
    required this.fontSize,
    required this.onFontSize,
    required this.onPage,
    required this.onHighlight,
    required this.onEditNote,
    required this.onDeleteHighlight,
    required this.onOcr,
  });

  static const double minFont = 14;
  static const double maxFont = 30;

  final int pageIndex;
  final int pageCount;

  /// Texto nativo de cada página (`pdfrx` → `PdfPage.loadText()`).
  final Future<List<String>> texts;

  /// Texto reconocido con OCR (páginas escaneadas).
  final Map<int, String> ocrTexts;

  /// Subrayados de este PDF (de todas las páginas).
  final List<PdfHighlight> highlights;
  final double fontSize;
  final ValueChanged<double> onFontSize;
  final ValueChanged<int> onPage;

  /// Selección [start, end) del texto adaptado de [page].
  final void Function(int page, int start, int end, String text, {required bool withNote}) onHighlight;
  final ValueChanged<PdfHighlight> onEditNote;
  final ValueChanged<PdfHighlight> onDeleteHighlight;
  final ValueChanged<int> onOcr;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surfaceContainerLowest,
      child: Column(
        children: [
          _Toolbar(
            pageIndex: pageIndex,
            pageCount: pageCount,
            fontSize: fontSize,
            onFontSize: onFontSize,
            onPage: onPage,
          ),
          const Divider(height: 1, color: AppColors.surfaceContainer),
          Expanded(
            child: FutureBuilder<List<String>>(
              future: texts,
              builder: (context, snap) {
                if (snap.hasError && !ocrTexts.containsKey(pageIndex)) {
                  return _Message(
                    icon: Symbols.error,
                    text: errorMessage(snap.error!),
                    action: _ocrButton(),
                  );
                }
                if (!snap.hasData && !ocrTexts.containsKey(pageIndex)) {
                  return const Center(child: CircularProgressIndicator(strokeWidth: 2));
                }
                final raw = ocrTexts[pageIndex] ?? snap.data?.elementAtOrNull(pageIndex) ?? '';
                final text = ReflowFormatter.format(raw);
                if (text.isEmpty) {
                  return _Message(
                    icon: Symbols.document_scanner,
                    text: ocrTexts.containsKey(pageIndex)
                        ? 'No se reconoció texto en esta página.'
                        : 'Esta página no tiene texto seleccionable: parece una imagen escaneada.',
                    action: _ocrButton(),
                  );
                }
                return _ReflowText(
                  key: ValueKey('reflow-$pageIndex'),
                  pageIndex: pageIndex,
                  text: text,
                  fromOcr: ocrTexts.containsKey(pageIndex),
                  fontSize: fontSize,
                  highlights: [for (final h in highlights) if (h.pageIndex == pageIndex) h],
                  onHighlight: onHighlight,
                  onEditNote: onEditNote,
                  onDeleteHighlight: onDeleteHighlight,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _ocrButton() => FilledButton.icon(
        onPressed: () => onOcr(pageIndex),
        icon: const Icon(Symbols.text_fields, size: 18),
        label: const Text('Extraer texto con OCR'),
      );
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.pageIndex,
    required this.pageCount,
    required this.fontSize,
    required this.onFontSize,
    required this.onPage,
  });

  final int pageIndex;
  final int pageCount;
  final double fontSize;
  final ValueChanged<double> onFontSize;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final smaller = fontSize > PdfReflowView.minFont;
    final larger = fontSize < PdfReflowView.maxFont;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 4),
      child: Row(
        children: [
          _FontButton(
            label: 'A-',
            tooltip: 'Reducir letra',
            size: 14,
            onPressed: smaller ? () => onFontSize(math.max(PdfReflowView.minFont, fontSize - 2)) : null,
          ),
          SizedBox(
            width: 36,
            child: Text(
              '${fontSize.round()}',
              textAlign: TextAlign.center,
              style: AppTypography.labelMd.copyWith(color: AppColors.onSurfaceVariant),
            ),
          ),
          _FontButton(
            label: 'A+',
            tooltip: 'Aumentar letra',
            size: 18,
            onPressed: larger ? () => onFontSize(math.min(PdfReflowView.maxFont, fontSize + 2)) : null,
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Página anterior',
            onPressed: pageIndex > 0 ? () => onPage(pageIndex - 1) : null,
            icon: const Icon(Symbols.chevron_left),
          ),
          Text(
            'Página ${pageIndex + 1}',
            style: AppTypography.labelLg.copyWith(color: AppColors.onSurface),
          ),
          IconButton(
            tooltip: 'Página siguiente',
            onPressed: pageIndex < pageCount - 1 ? () => onPage(pageIndex + 1) : null,
            icon: const Icon(Symbols.chevron_right),
          ),
        ],
      ),
    );
  }
}

class _FontButton extends StatelessWidget {
  const _FontButton({required this.label, required this.tooltip, required this.size, required this.onPressed});

  final String label;
  final String tooltip;
  final double size;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: Semantics(
          button: true,
          enabled: onPressed != null,
          label: tooltip,
          excludeSemantics: true,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(minimumSize: const Size(44, 40), padding: EdgeInsets.zero),
            child: Text(label, style: TextStyle(fontSize: size, fontWeight: FontWeight.w700)),
          ),
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: AppColors.outline),
              const SizedBox(height: AppSpacing.sm),
              Text(
                text,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMd.copyWith(color: AppColors.onSurfaceVariant),
              ),
              if (action != null) ...[const SizedBox(height: AppSpacing.md), action!],
            ],
          ),
        ),
      );
}

/// Texto adaptado y seleccionable de una página, con sus subrayados.
class _ReflowText extends StatelessWidget {
  const _ReflowText({
    super.key,
    required this.pageIndex,
    required this.text,
    required this.fromOcr,
    required this.fontSize,
    required this.highlights,
    required this.onHighlight,
    required this.onEditNote,
    required this.onDeleteHighlight,
  });

  final int pageIndex;
  final String text;
  final bool fromOcr;
  final double fontSize;
  final List<PdfHighlight> highlights;
  final void Function(int page, int start, int end, String text, {required bool withNote}) onHighlight;
  final ValueChanged<PdfHighlight> onEditNote;
  final ValueChanged<PdfHighlight> onDeleteHighlight;

  @override
  Widget build(BuildContext context) {
    final style = AppTypography.bodyLg.copyWith(
      fontSize: fontSize,
      height: 1.6,
      color: AppColors.onSurface,
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.md, AppSpacing.lg, 88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (fromOcr)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                'Texto reconocido con OCR',
                style: AppTypography.labelMd.copyWith(color: AppColors.primary),
              ),
            ),
          SelectableText.rich(
            TextSpan(style: style, children: highlightSpans(text, highlights)),
            contextMenuBuilder: (context, state) {
              final selection = state.textEditingValue.selection;
              final items = [
                if (selection.isValid && !selection.isCollapsed) ...[
                  ContextMenuButtonItem(
                    label: 'Subrayar',
                    onPressed: () {
                      state.hideToolbar();
                      _emit(selection, withNote: false);
                    },
                  ),
                  ContextMenuButtonItem(
                    label: 'Subrayar con nota',
                    onPressed: () {
                      state.hideToolbar();
                      _emit(selection, withNote: true);
                    },
                  ),
                ],
                ...state.contextMenuButtonItems,
              ];
              return AdaptiveTextSelectionToolbar.buttonItems(
                anchors: state.contextMenuAnchors,
                buttonItems: items,
              );
            },
          ),
          if (highlights.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              highlights.length == 1 ? '1 subrayado en esta página' : '${highlights.length} subrayados en esta página',
              style: AppTypography.labelLg.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final h in highlights)
              _HighlightCard(
                highlight: h,
                onEditNote: () => onEditNote(h),
                onDelete: () => onDeleteHighlight(h),
              ),
          ],
        ],
      ),
    );
  }

  void _emit(TextSelection selection, {required bool withNote}) {
    final start = math.max(0, math.min(selection.start, selection.end));
    final end = math.min(text.length, math.max(selection.start, selection.end));
    if (end <= start) return;
    onHighlight(pageIndex, start, end, text.substring(start, end), withNote: withNote);
  }
}

/// Divide [text] en tramos con o sin subrayado. Si un subrayado ya no cae
/// sobre su fragmento (texto distinto), se busca el fragmento en la página.
List<TextSpan> highlightSpans(String text, List<PdfHighlight> highlights) {
  final marked = List<bool>.filled(text.length, false);
  for (final h in highlights) {
    var start = h.start, end = h.end;
    final fits = start >= 0 && end <= text.length && start < end && text.substring(start, end) == h.text;
    if (!fits) {
      start = text.indexOf(h.text);
      if (start < 0 || h.text.isEmpty) continue;
      end = start + h.text.length;
    }
    for (var i = start; i < end; i++) {
      marked[i] = true;
    }
  }
  final spans = <TextSpan>[];
  var i = 0;
  while (i < text.length) {
    final on = marked[i];
    var j = i;
    while (j < text.length && marked[j] == on) {
      j++;
    }
    spans.add(TextSpan(
      text: text.substring(i, j),
      style: on ? const TextStyle(backgroundColor: kHighlightColor) : null,
    ));
    i = j;
  }
  return spans;
}

class _HighlightCard extends StatelessWidget {
  const _HighlightCard({required this.highlight, required this.onEditNote, required this.onDelete});

  final PdfHighlight highlight;
  final VoidCallback onEditNote;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: AppSpacing.xs),
        padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, 0, AppSpacing.sm),
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerLow,
          borderRadius: AppRadius.lgAll,
          border: Border(left: BorderSide(color: Color(0xFFFFC21A), width: 4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    highlight.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySm.copyWith(color: AppColors.onSurface, fontStyle: FontStyle.italic),
                  ),
                  if (highlight.hasNote) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Nota: ${highlight.note}',
                      style: AppTypography.bodySm.copyWith(color: AppColors.primary),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: highlight.hasNote ? 'Editar nota' : 'Añadir nota',
              onPressed: onEditNote,
              icon: const Icon(Symbols.edit_note, size: 20),
            ),
            IconButton(
              tooltip: 'Quitar subrayado',
              onPressed: onDelete,
              icon: const Icon(Symbols.delete, size: 20),
            ),
          ],
        ),
      );
}
