import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/services/incoming_files_service.dart';
import '../../domain/domain.dart';
import '../providers/core_providers.dart';
import '../providers/result_extensions.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/dialogs.dart';
import '../widgets/feedback.dart';
import '../widgets/pdf_delivery.dart';
import '../widgets/pdf_reflow_view.dart';
import 'document_detail_screen.dart';
import 'pdf_tools_flows.dart';

// -----------------------------------------------------------------------------
// Entradas
// -----------------------------------------------------------------------------

/// Herramientas → "Lector PDF": elige un PDF (dispositivo o GridScan) y lo abre.
Future<void> runPdfReaderTool(BuildContext context, WidgetRef ref) async {
  final pdf = (await pickPdfs(context, ref)).firstOrNull;
  if (pdf == null || !context.mounted) return;
  await openPdfViewer(context, ref, pdf);
}

/// Archivos → "Abrir PDF": selector del sistema directamente.
Future<void> openExternalPdf(BuildContext context, WidgetRef ref) async {
  final pdf = await pickDevicePdf(context, ref);
  if (pdf == null || !context.mounted) return;
  await openPdfViewer(context, ref, pdf);
}

/// Abre [pdf] en el lector. Si está cifrado, se muestra una copia descifrada
/// en memoria; compartir y firmar siguen usando el original.
Future<void> openPdfViewer(BuildContext context, WidgetRef ref, PickedPdf pdf) async {
  var renderBytes = pdf.bytes;
  final password = pdf.password;
  if (password != null) {
    final plain = await runTask(
      context,
      'Abriendo PDF protegido…',
      () => ref.read(pdfEngineProvider).decrypt(pdf.bytes, password: password),
    );
    if (plain == null || !context.mounted) return;
    renderBytes = plain;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PdfViewerScreen(pdf: pdf, renderBytes: renderBytes)),
  );
}

/// Archivos recibidos de otra app ("Abrir con" / "Compartir").
///
/// - PDF → lector (si llegan varios, se abre el primero).
/// - Imágenes → documento nuevo con una página por imagen.
Future<void> handleIncomingFiles(BuildContext context, WidgetRef ref, List<IncomingFile> files) async {
  if (files.isEmpty) return;
  final pdfs = files.where((f) => f.kind == IncomingKind.pdf).toList();
  final images = files.where((f) => f.kind == IncomingKind.image).toList();

  if (pdfs.isNotEmpty) {
    final first = pdfs.first;
    final Uint8List bytes;
    try {
      bytes = await File(first.path).readAsBytes();
    } catch (e) {
      if (context.mounted) showAppSnack(context, 'No se pudo leer "${first.name}"', error: true);
      return;
    }
    if (!context.mounted) return;
    final pdf = await unlockPdf(context, ref, first.name, bytes);
    if (pdf == null || !context.mounted) return;
    if (files.length > 1) {
      showAppSnack(context, 'Se abrió "${first.name}" (${files.length} archivos recibidos)', icon: Symbols.info);
    }
    await openPdfViewer(context, ref, pdf);
    return;
  }

  if (images.isNotEmpty) {
    final result = await runTask(
      context,
      'Importando ${images.length == 1 ? '1 imagen' : '${images.length} imágenes'}…',
      () async => (await ref
              .read(captureSaverProvider)
              .save([for (final f in images) CapturedFrame.file(f.path)]))
          .unwrap(),
    );
    if (result == null || !context.mounted) return;
    showAppSnack(context, 'Imágenes importadas como documento', icon: Symbols.image);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DocumentDetailScreen(documentId: result)),
    );
    return;
  }

  showAppSnack(context, 'GridScan solo puede abrir PDFs e imágenes', error: true);
}

// -----------------------------------------------------------------------------
// Pantalla
// -----------------------------------------------------------------------------

/// Dirección de lectura del lector PDF.
enum PdfReadingMode {
  /// Una página por pantalla, deslizando de arriba abajo (predeterminado).
  vertical,

  /// Una página por pantalla, deslizando en horizontal (diapositivas).
  horizontal,
}

/// Lector PDF: una página por vista (deslizando en vertical u horizontal) con zoom
/// (pellizco o doble toque), indicador `X / N`, panel de miniaturas para
/// saltar entre páginas, Modo Lectura (Reflow) con subrayados exportables a
/// Markdown y acciones Compartir · Firmar / Editar · Importar.
class PdfViewerScreen extends ConsumerStatefulWidget {
  const PdfViewerScreen({super.key, required this.pdf, required this.renderBytes});

  /// PDF original (con su contraseña si la tiene).
  final PickedPdf pdf;

  /// Bytes sin cifrar que se rasterizan para mostrar.
  final Uint8List renderBytes;

  @override
  ConsumerState<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends ConsumerState<PdfViewerScreen> {
  static const double _pageDpi = 140;
  static const double _thumbDpi = 40;
  static const int _cacheLimit = 40;

  PdfReadingMode _mode = PdfReadingMode.vertical;
  PageController _pages = PageController();
  final _scaffold = GlobalKey<ScaffoldState>();
  final LinkedHashMap<String, Future<Uint8List>> _cache = LinkedHashMap();
  List<double>? _ratios;
  int _current = 0;
  bool _zoomed = false;

  // Modo Lectura (Reflow).
  bool _reflow = false;
  double _fontSize = 18;
  Future<List<String>>? _texts;
  final Map<int, String> _ocrTexts = {};
  List<PdfHighlight> _highlights = const [];
  bool _highlightsLoaded = false;
  String? _pdfKeyCache;

  int get _count => widget.pdf.pageCount;

  /// Huella del PDF original: los subrayados se asocian al archivo.
  String get _pdfKey => _pdfKeyCache ??= crypto.sha1.convert(widget.pdf.bytes).toString();

  @override
  void initState() {
    super.initState();
    _loadRatios();
  }

  Future<void> _loadRatios() async {
    try {
      final sizes = await ref.read(pdfEngineProvider).pageSizes(widget.renderBytes);
      if (mounted) setState(() => _ratios = [for (final s in sizes) s.width / s.height]);
    } catch (_) {
      // Sin tamaños se usa la proporción A4.
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  double _ratio(int i) => _ratios?.elementAtOrNull(i) ?? 210 / 297;

  /// Render cacheado (LRU) de la página [i] a [dpi].
  Future<Uint8List> _render(int i, double dpi) {
    final key = '$i@$dpi';
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit;
    final future = ref.read(pdfEngineProvider).renderPage(widget.renderBytes, i, dpi: dpi);
    _cache[key] = future;
    // Un fallo no se cachea: se reintenta al volver a la página.
    future.catchError((Object _) {
      _cache.remove(key);
      return Uint8List(0);
    });
    while (_cache.length > _cacheLimit) {
      _cache.remove(_cache.keys.first);
    }
    return future;
  }

  void _onPageChanged(int i) {
    setState(() {
      _current = i;
      _zoomed = false;
    });
  }

  void _goTo(int i) {
    if (i < 0 || i >= _count) return;
    if (_reflow) {
      setState(() => _current = i);
      return;
    }
    if (!_pages.hasClients) return;
    if ((i - _current).abs() > 3) {
      _pages.jumpToPage(i);
    } else {
      _pages.animateToPage(i, duration: AppDurations.slow, curve: Curves.easeOutCubic);
    }
  }

  /// Cambia la dirección de lectura conservando la página actual.
  void _setMode(PdfReadingMode mode) {
    if (mode == _mode) return;
    _resetControllers(() => _mode = mode);
  }

  /// Recrea el controlador en la página actual (cambio de modo o vuelta
  /// del Modo Lectura) y aplica [change] en el mismo `setState`.
  void _resetControllers(VoidCallback change) {
    final page = _current;
    final oldPages = _pages;
    setState(() {
      change();
      _zoomed = false;
      _pages = PageController(initialPage: page);
    });
    // El controlador anterior sigue enganchado hasta que se reconstruye la vista.
    WidgetsBinding.instance.addPostFrameCallback((_) => oldPages.dispose());
  }

  // ---------------------------------------------------------------------------
  // Modo Lectura (Reflow) y subrayados
  // ---------------------------------------------------------------------------

  void _toggleReflow() {
    if (_reflow) {
      _resetControllers(() => _reflow = false);
      return;
    }
    setState(() {
      _reflow = true;
      _texts ??= ref.read(pdfEngineProvider).pageTexts(widget.renderBytes);
    });
    _loadHighlights();
  }

  Future<List<PdfHighlight>> _loadHighlights() async {
    if (_highlightsLoaded) return _highlights;
    try {
      final list = await ref.read(pdfHighlightRepositoryProvider).forPdf(_pdfKey);
      if (mounted) {
        setState(() {
          _highlights = list;
          _highlightsLoaded = true;
        });
      }
      return list;
    } catch (e) {
      if (mounted) showAppSnack(context, errorMessage(e), error: true);
      return _highlights;
    }
  }

  Future<void> _addHighlight(int page, int start, int end, String text, {required bool withNote}) async {
    String? note;
    if (withNote) {
      note = await showTextInputDialog(context, title: 'Nota del subrayado', label: 'Nota', confirmLabel: 'Guardar');
      if (note == null || !mounted) return;
    }
    try {
      final h = await ref.read(pdfHighlightRepositoryProvider).add(
            pdfKey: _pdfKey,
            pdfName: widget.pdf.baseName,
            pageIndex: page,
            start: start,
            end: end,
            text: text,
            note: note,
          );
      if (!mounted) return;
      setState(() => _highlights = [..._highlights, h]);
      showAppSnack(context, h.hasNote ? 'Subrayado con nota guardado' : 'Texto subrayado',
          icon: Symbols.format_ink_highlighter);
    } catch (e) {
      if (mounted) showAppSnack(context, errorMessage(e), error: true);
    }
  }

  Future<void> _editNote(PdfHighlight h) async {
    final note = await showTextInputDialog(
      context,
      title: h.hasNote ? 'Editar nota' : 'Añadir nota',
      label: 'Nota',
      initialValue: h.note ?? '',
      confirmLabel: 'Guardar',
    );
    if (note == null || !mounted) return;
    try {
      await ref.read(pdfHighlightRepositoryProvider).updateNote(h.id, note);
      if (!mounted) return;
      final updated = h.withNote(note);
      setState(() => _highlights = [for (final x in _highlights) x.id == h.id ? updated : x]);
    } catch (e) {
      if (mounted) showAppSnack(context, errorMessage(e), error: true);
    }
  }

  Future<void> _deleteHighlight(PdfHighlight h) async {
    try {
      await ref.read(pdfHighlightRepositoryProvider).delete(h.id);
      if (!mounted) return;
      setState(() => _highlights = [for (final x in _highlights) if (x.id != h.id) x]);
      showAppSnack(context, 'Subrayado eliminado', icon: Symbols.delete);
    } catch (e) {
      if (mounted) showAppSnack(context, errorMessage(e), error: true);
    }
  }

  /// Página escaneada sin texto vectorial: se renderiza y se pasa por OCR.
  Future<void> _ocrPage(int page) async {
    final text = await runTask(context, 'Reconociendo texto de la página ${page + 1}…', () async {
      final png = await ref.read(pdfEngineProvider).renderPage(widget.renderBytes, page, dpi: 200);
      final path = await ref.read(processingServiceProvider).writeShareFile('reflow_ocr_${page + 1}.png', png);
      return ref.read(ocrEngineProvider).recognizeImageFile(path);
    });
    if (text == null || !mounted) return;
    setState(() => _ocrTexts[page] = text);
  }

  /// ⋮ → "Exportar subrayados (.md)".
  Future<void> _exportHighlights() async {
    final list = await _loadHighlights();
    if (!mounted) return;
    if (list.isEmpty) {
      showAppSnack(context, 'Aún no hay subrayados: activa el Modo Lectura y selecciona texto', icon: Symbols.info);
      return;
    }
    final markdown = HighlightsMarkdown.build(widget.pdf.baseName, list, exportedAt: DateTime.now());
    await shareFile(
      context,
      ref,
      bytes: Uint8List.fromList(utf8.encode(markdown)),
      fileName: HighlightsMarkdown.fileName(widget.pdf.baseName),
      mimeType: 'text/markdown',
    );
  }

  Widget _reflowReader() => PdfReflowView(
        pageIndex: _current,
        pageCount: _count,
        texts: _texts ??= ref.read(pdfEngineProvider).pageTexts(widget.renderBytes),
        ocrTexts: _ocrTexts,
        highlights: _highlights,
        fontSize: _fontSize,
        onFontSize: (v) => setState(() => _fontSize = v),
        onPage: _goTo,
        onHighlight: _addHighlight,
        onEditNote: _editNote,
        onDeleteHighlight: _deleteHighlight,
        onOcr: _ocrPage,
      );

  void _onZoomChanged(bool zoomed) {
    if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
  }

  /// Lector paginado: una página completa por vista, centrada, en la
  /// dirección de lectura elegida. Con zoom activo el `PageView` deja de
  /// aceptar arrastres y el gesto lo gana el `InteractiveViewer` (desplaza la
  /// página ampliada en lugar de saltar a la siguiente).
  Widget _pagedReader(Axis axis) => PageView.builder(
        key: ValueKey(axis),
        controller: _pages,
        scrollDirection: axis,
        physics: _zoomed ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
        itemCount: _count,
        onPageChanged: _onPageChanged,
        itemBuilder: (_, i) => _ZoomablePage(
          key: ValueKey(i),
          ratio: _ratio(i),
          image: _render(i, _pageDpi),
          pageNumber: i + 1,
          padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, 56),
          onZoomChanged: _onZoomChanged,
        ),
      );

  Future<void> _askPage() async {
    final answer = await showTextInputDialog(
      context,
      title: 'Ir a la página',
      label: 'Página (1-$_count)',
      initialValue: '${_current + 1}',
      confirmLabel: 'Ir',
    );
    if (answer == null || !mounted) return;
    final n = int.tryParse(answer);
    if (n == null || n < 1 || n > _count) {
      showAppSnack(context, 'Indica una página entre 1 y $_count', error: true);
      return;
    }
    _goTo(n - 1);
  }

  String get _fileName => widget.pdf.name.toLowerCase().endsWith('.pdf') ? widget.pdf.name : '${widget.pdf.name}.pdf';

  Future<void> _share() => shareFile(context, ref, bytes: widget.pdf.bytes, fileName: _fileName);

  Future<void> _edit() {
    final pdf = widget.pdf;
    void after(BuildContext sheet, SheetTask task) => Navigator.pop(sheet, task);
    return runActionSheet(
      context,
      title: 'Firmar / Editar',
      subtitle: '${pdf.name}${Formatters.separator}${Formatters.pageCount(pdf.pageCount)}',
      children: (sheet) => [
        SheetAction(
          icon: Symbols.draw,
          label: 'Firmar',
          onTap: () => after(sheet, () => runSignPdfTool(context, ref, input: pdf)),
        ),
        SheetAction(
          icon: Symbols.reorder,
          label: 'Reordenar o eliminar páginas',
          onTap: () => after(sheet, () => runReorderTool(context, ref, input: pdf)),
        ),
        SheetAction(
          icon: Symbols.call_split,
          label: 'Extraer páginas',
          onTap: () => after(sheet, () => runSplitTool(context, ref, input: pdf)),
        ),
        SheetAction(
          icon: Symbols.compress,
          label: 'Comprimir',
          onTap: () => after(sheet, () => runCompressTool(context, ref, input: pdf)),
        ),
        SheetAction(
          icon: Symbols.enhanced_encryption,
          label: 'Proteger con contraseña',
          onTap: () => after(sheet, () => runProtectTool(context, ref, input: pdf)),
        ),
      ],
    );
  }

  /// Convierte cada página en imagen y crea un documento editable.
  Future<void> _import() async {
    final pdf = widget.pdf;
    final documentId = await runTask(
      context,
      'Importando ${Formatters.pageCount(pdf.pageCount)}…',
      () async {
        final jpegs = await ref.read(pdfEngineProvider).toJpegs(widget.renderBytes, dpi: 150, quality: 90);
        // Las páginas ya son el documento final: se guardan sin filtro
        // (mismo trato que las del escáner nativo).
        final frames = [for (final j in jpegs) CapturedFrame.memory(j, fromScanner: true)];
        return (await ref.read(captureSaverProvider).save(frames, title: pdf.baseName)).unwrap();
      },
    );
    if (documentId == null || !mounted) return;
    showAppSnack(context, '"${pdf.baseName}" añadido a tu biblioteca', icon: Symbols.library_add);
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => DocumentDetailScreen(documentId: documentId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pdf = widget.pdf;
    return Scaffold(
      key: _scaffold,
      backgroundColor: AppColors.surfaceContainer,
      drawer: _PagesDrawer(
        title: pdf.baseName,
        count: _count,
        current: _current,
        ratio: _ratio,
        thumbnail: (i) => _render(i, _thumbDpi),
        onSelect: (i) {
          Navigator.of(context).pop(); // cierra el panel
          _goTo(i);
        },
      ),
      appBar: AppBar(
        backgroundColor: AppColors.surfaceContainerLowest,
        automaticallyImplyLeading: false,
        leadingWidth: 96,
        leading: Row(
          children: [
            const BackButton(),
            IconButton(
              tooltip: 'Páginas',
              onPressed: () => _scaffold.currentState?.openDrawer(),
              icon: const Icon(Symbols.menu),
            ),
          ],
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              pdf.baseName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface),
            ),
            Text(
              [
                Formatters.pageCount(_count),
                Formatters.fileSize(pdf.bytes.length),
                if (pdf.password != null) 'Protegido',
              ].join(Formatters.separator),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          if (_reflow)
            const SizedBox.shrink()
          else if (_mode == PdfReadingMode.vertical)
            IconButton(
              tooltip: 'Lectura horizontal',
              onPressed: () => _setMode(PdfReadingMode.horizontal),
              icon: const Icon(Symbols.view_carousel),
            )
          else
            IconButton(
              tooltip: 'Lectura vertical',
              onPressed: () => _setMode(PdfReadingMode.vertical),
              icon: const Icon(Symbols.view_agenda),
            ),
          IconButton(
            tooltip: _reflow ? 'Salir del Modo Lectura' : 'Modo Lectura',
            isSelected: _reflow,
            onPressed: _toggleReflow,
            icon: const Icon(Symbols.chrome_reader_mode),
            selectedIcon: const Icon(Symbols.chrome_reader_mode, fill: 1, color: AppColors.primary),
          ),
          IconButton(tooltip: 'Compartir', onPressed: _share, icon: const Icon(Symbols.share)),
          PopupMenuButton<String>(
            tooltip: 'Más opciones',
            icon: const Icon(Symbols.more_vert),
            onSelected: (v) => switch (v) {
              'edit' => _edit(),
              'import' => _import(),
              'goto' => _askPage(),
              'highlights' => _exportHighlights(),
              'save' => saveFileToDevice(context, bytes: pdf.bytes, fileName: _fileName),
              'print' => previewAndPrint(context, bytes: widget.renderBytes, fileName: _fileName),
              _ => null,
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: _MenuRow(Symbols.draw, 'Firmar / Editar')),
              PopupMenuItem(value: 'import', child: _MenuRow(Symbols.library_add, 'Importar a mi biblioteca')),
              PopupMenuItem(value: 'goto', child: _MenuRow(Symbols.move_down, 'Ir a página')),
              PopupMenuItem(value: 'highlights', child: _MenuRow(Symbols.markdown, 'Exportar subrayados (.md)')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'save', child: _MenuRow(Symbols.download, 'Guardar en el dispositivo')),
              PopupMenuItem(value: 'print', child: _MenuRow(Symbols.print, 'Imprimir')),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: _reflow
                ? _reflowReader()
                : _pagedReader(switch (_mode) {
                    PdfReadingMode.vertical => Axis.vertical,
                    PdfReadingMode.horizontal => Axis.horizontal,
                  }),
          ),
          Positioned(
            bottom: AppSpacing.md + MediaQuery.paddingOf(context).bottom,
            left: 0,
            right: 0,
            child: Center(
              child: Semantics(
                button: true,
                label: 'Página ${_current + 1} de $_count',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: _askPage,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.inverseSurface.withValues(alpha: 0.82),
                      borderRadius: AppRadius.pill,
                    ),
                    child: Text(
                      '${_current + 1} / $_count',
                      style: AppTypography.labelLg.copyWith(color: AppColors.inverseOnSurface),
                    ),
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

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: AppSpacing.sm),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ],
      );
}

/// Panel lateral con las miniaturas numeradas de todas las páginas. Se
/// renderizan bajo demanda (solo las visibles).
class _PagesDrawer extends StatefulWidget {
  const _PagesDrawer({
    required this.title,
    required this.count,
    required this.current,
    required this.ratio,
    required this.thumbnail,
    required this.onSelect,
  });

  final String title;
  final int count;
  final int current;
  final double Function(int) ratio;
  final Future<Uint8List> Function(int) thumbnail;
  final ValueChanged<int> onSelect;

  @override
  State<_PagesDrawer> createState() => _PagesDrawerState();
}

class _PagesDrawerState extends State<_PagesDrawer> {
  static const double _itemExtent = 196;
  late final _scroll = ScrollController(
    initialScrollOffset: math.max(0, (widget.current - 1) * _itemExtent),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 220,
      backgroundColor: AppColors.surfaceContainerLow,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xs),
              child: Text('Páginas', style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Text(
                '${widget.title}${Formatters.separator}${Formatters.pageCount(widget.count)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                itemExtent: _itemExtent,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                itemCount: widget.count,
                itemBuilder: (_, i) {
                  final selected = i == widget.current;
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: 'Ir a la página ${i + 1}',
                    excludeSemantics: true,
                    child: GestureDetector(
                      onTap: () => widget.onSelect(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                        child: Column(
                          children: [
                            Expanded(
                              child: Center(
                                child: AspectRatio(
                                  aspectRatio: widget.ratio(i),
                                  child: AnimatedContainer(
                                    duration: AppDurations.medium,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: selected ? AppColors.brandBlue : AppColors.outlineVariant,
                                        width: selected ? 2.5 : 1,
                                      ),
                                      boxShadow: selected ? AppShadows.card : null,
                                    ),
                                    child: _PageBitmap(image: widget.thumbnail(i), compact: true),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                              decoration: BoxDecoration(
                                color: selected ? AppColors.brandBlue : Colors.transparent,
                                borderRadius: AppRadius.pill,
                              ),
                              child: Text(
                                '${i + 1}',
                                style: AppTypography.labelMd.copyWith(
                                  color: selected ? AppColors.onPrimary : AppColors.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Página con zoom por pellizco y doble toque. Sin zoom, el arrastre lo gana
/// el `PageView` que la contiene para cambiar de página.
class _ZoomablePage extends StatefulWidget {
  const _ZoomablePage({
    super.key,
    required this.ratio,
    required this.image,
    required this.pageNumber,
    required this.padding,
    required this.onZoomChanged,
  });

  final double ratio;
  final Future<Uint8List> image;
  final int pageNumber;
  final EdgeInsets padding;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomablePage> createState() => _ZoomablePageState();
}

class _ZoomablePageState extends State<_ZoomablePage> with SingleTickerProviderStateMixin {
  final _transform = TransformationController();
  late final AnimationController _anim = AnimationController(vsync: this, duration: AppDurations.slow);
  Animation<Matrix4>? _zoomAnimation;
  Offset _tap = Offset.zero;

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      if (_zoomAnimation case final a?) _transform.value = a.value;
    });
  }

  @override
  void dispose() {
    _anim.dispose();
    _transform.dispose();
    super.dispose();
  }

  bool get _isZoomed => _transform.value.getMaxScaleOnAxis() > 1.01;

  void _toggleZoom() {
    final Matrix4 target;
    if (_isZoomed) {
      target = Matrix4.identity();
    } else {
      const scale = 2.5;
      target = Matrix4.identity()
        ..translateByDouble(-_tap.dx * (scale - 1), -_tap.dy * (scale - 1), 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
    }
    _zoomAnimation = Matrix4Tween(begin: _transform.value, end: target)
        .animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0);
    widget.onZoomChanged(!_isZoomed);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _tap = d.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 1,
        maxScale: 6,
        onInteractionEnd: (_) => widget.onZoomChanged(_isZoomed),
        child: Center(
          child: Padding(
            padding: widget.padding,
            child: AspectRatio(
              aspectRatio: widget.ratio,
              child: Semantics(
                image: true,
                label: 'Página ${widget.pageNumber}',
                child: DecoratedBox(
                  decoration: const BoxDecoration(color: Colors.white, boxShadow: AppShadows.card),
                  child: _PageBitmap(image: widget.image),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Imagen de una página rasterizada (con estados de carga y error).
class _PageBitmap extends StatelessWidget {
  const _PageBitmap({required this.image, this.compact = false});

  final Future<Uint8List> image;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: image,
      builder: (context, snap) {
        if (snap.hasData && snap.data!.isNotEmpty) {
          return Image.memory(snap.data!, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium);
        }
        if (snap.hasError || (snap.hasData && snap.data!.isEmpty)) {
          return Center(
            child: compact
                ? const Icon(Symbols.broken_image, size: 18, color: AppColors.outline)
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Symbols.broken_image, size: 32, color: AppColors.outline),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          errorMessage(snap.error ?? 'Vista previa no disponible'),
                          textAlign: TextAlign.center,
                          style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
          );
        }
        return Center(
          child: SizedBox.square(
            dimension: compact ? 14 : 28,
            child: const CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
    );
  }
}
