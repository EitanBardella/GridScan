import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/services/pdf_engine_service.dart' show StampPlacement;
import '../../data/services/processing_service.dart' show NormalizedRect;
import '../../domain/domain.dart';
import '../providers/core_providers.dart';
import '../providers/document_providers.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/edit_tools.dart';
import '../widgets/feedback.dart';
import '../widgets/ocr_sheet.dart';
import 'redact_screen.dart';
import 'signature_screen.dart';

/// Editor de una página: vista grande con zoom, paso entre páginas y
/// herramientas (recortar, girar, filtro, OCR, firmar).
class PageEditorScreen extends ConsumerStatefulWidget {
  const PageEditorScreen({
    super.key,
    required this.documentId,
    required this.initialPageId,
  });

  final String documentId;
  final String initialPageId;

  @override
  ConsumerState<PageEditorScreen> createState() => _PageEditorScreenState();
}

class _PageEditorScreenState extends ConsumerState<PageEditorScreen> {
  PageController? _pager;
  late String _pageId = widget.initialPageId;
  bool _busy = false;

  @override
  void dispose() {
    _pager?.dispose();
    super.dispose();
  }

  DocumentActions get _actions => ref.read(documentActionsProvider);

  // ---------------------------------------------------------------------------
  // Herramientas
  // ---------------------------------------------------------------------------

  Future<void> _chooseFilter(ScannedPage page) async {
    const adjustChoice = 'adjust';
    final choice = await showActionSheet<Object>(
      context,
      title: 'Filtro de la página',
      subtitle: 'El original se conserva siempre',
      children: (sheet) => [
        for (final f in ScanFilterType.values)
          SheetAction(
            icon: filterIcon(f),
            label: f.label,
            trailing: f == page.filter
                ? const Icon(Symbols.check_circle, color: AppColors.primary, fill: 1)
                : null,
            onTap: () => Navigator.pop(sheet, f),
          ),
        SheetAction(
          icon: Symbols.tune,
          label: 'Brillo y contraste',
          trailing: page.hasAdjustments
              ? Text('${_signed(page.brightness)} / ${_signed(page.contrast)}',
                  style: AppTypography.labelMd.copyWith(color: AppColors.onSurfaceVariant))
              : null,
          onTap: () => Navigator.pop(sheet, adjustChoice),
        ),
      ],
    );
    if (!mounted) return;
    if (choice == adjustChoice) return _adjust(page);
    final filter = choice is ScanFilterType ? choice : null;
    if (filter == null || filter == page.filter) return;
    await _pageTask(
      'Aplicando ${filter.label}…',
      () => ref.read(processingServiceProvider).applyFilter(page, filter),
      success: 'Filtro "${filter.label}" aplicado',
    );
  }

  static String _signed(int v) => v > 0 ? '+$v' : '$v';

  Future<void> _adjust(ScannedPage page) async {
    final a = await showAdjustSheet(context, page);
    if (a == null || !mounted) return;
    if (a.brightness == page.brightness && a.contrast == page.contrast) return;
    await _pageTask(
      'Ajustando brillo y contraste…',
      () => ref.read(processingServiceProvider).adjustImage(page, brightness: a.brightness, contrast: a.contrast),
      success: a.brightness == 0 && a.contrast == 0 ? 'Ajustes restablecidos' : 'Brillo y contraste aplicados',
    );
  }

  /// Censura destructiva de zonas de la página.
  Future<void> _redact(DocumentProject d, ScannedPage page, int index) async {
    final aspect = await imageAspectRatio(page.displayImagePath);
    if (!mounted) return;
    final areas = await Navigator.of(context).push(
      MaterialPageRoute<List<NormalizedRect>>(
        builder: (_) => RedactScreen(
          imagePath: page.displayImagePath,
          aspectRatio: aspect,
          pageLabel: 'Censurar página ${index + 1}',
        ),
      ),
    );
    if (areas == null || areas.isEmpty || !mounted) return;
    final ok = await _pageTask(
      'Censurando…',
      () => ref.read(processingServiceProvider).redact(page, areas),
      success: areas.length == 1 ? 'Zona censurada' : '${areas.length} zonas censuradas',
    );
    // Un PDF exportado antes conservaría los datos: se descarta.
    final latest = ref.read(documentProvider(widget.documentId)).value ?? d;
    final pdf = latest.pdfPath;
    if (!ok || pdf == null || !mounted) return;
    await ref.read(fileStorageServiceProvider).deleteFile(pdf);
    final r = await _actions.save(latest.copyWith(clearPdf: true));
    if (mounted && r.isFailed) showResult(context, r);
  }

  /// Estampa un dato del perfil (nombre, DNI…) como la firma.
  Future<void> _fill(ScannedPage page, int index) async {
    final text = await pickFillText(context, ref);
    if (text == null || text.trim().isEmpty || !mounted) return;
    final png = await renderTextStamp(text.trim());
    final aspect = await imageAspectRatio(page.displayImagePath);
    if (!mounted) return;
    final stamp = SignatureSelection(png);
    final placement = await Navigator.of(context).push(
      MaterialPageRoute<StampPlacement>(
        builder: (_) => SignaturePlacementScreen(
          signature: stamp,
          pageAspectRatio: aspect,
          imagePath: page.displayImagePath,
          pageLabel: 'Rellenar página ${index + 1}',
          hint: 'Arrastra el texto hasta el campo del formulario y ajusta el tamaño.',
        ),
      ),
    );
    if (placement == null || !mounted) return;
    await _pageTask(
      'Estampando texto…',
      () => ref.read(processingServiceProvider).signPage(page, stamp.png, placement),
      success: 'Texto estampado en la página ${index + 1}',
    );
  }

  Future<void> _rotate(ScannedPage page) => _pageTask(
        'Girando página…',
        () => ref.read(processingServiceProvider).rotate(page),
      );

  Future<void> _crop(ScannedPage page) async {
    final processing = ref.read(processingServiceProvider);
    final action = await showActionSheet<String>(
      context,
      title: 'Recortar página',
      subtitle: 'El original se conserva siempre',
      children: (sheet) => [
        SheetAction(
          icon: Symbols.crop,
          label: 'Recortar manualmente',
          onTap: () => Navigator.pop(sheet, 'crop'),
        ),
        if (page.croppedImagePath != null)
          SheetAction(
            icon: Symbols.restart_alt,
            label: 'Restablecer recorte',
            onTap: () => Navigator.pop(sheet, 'reset'),
          ),
      ],
    );
    if (action == null || !mounted) return;
    if (action == 'reset') {
      await _pageTask('Restableciendo…', () => processing.resetCrop(page), success: 'Recorte eliminado');
    } else {
      // El recortador es una pantalla nativa: sin snackbar de progreso.
      await _pageTask(null, () => processing.cropManually(page), success: 'Página recortada');
    }
  }

  Future<void> _sign(DocumentProject d, ScannedPage page, int index) async {
    final signature = await pickSignature(context);
    if (signature == null || !mounted) return;
    final aspect = await imageAspectRatio(page.displayImagePath);
    if (!mounted) return;
    final placement = await Navigator.of(context).push(
      MaterialPageRoute<StampPlacement>(
        builder: (_) => SignaturePlacementScreen(
          signature: signature,
          pageAspectRatio: aspect,
          imagePath: page.displayImagePath,
          pageLabel: 'Firmar página ${index + 1}',
        ),
      ),
    );
    if (placement == null || !mounted) return;
    final ok = await _pageTask(
      'Estampando firma…',
      () => ref.read(processingServiceProvider).signPage(page, signature.png, placement),
      success: 'Firma estampada en la página ${index + 1}',
    );
    if (!ok || !mounted || d.isSigned) return;
    final latest = ref.read(documentProvider(widget.documentId)).value ?? d;
    final r = await _actions.save(latest.copyWith(isSigned: true));
    if (mounted && r.isFailed) showResult(context, r);
  }

  Future<void> _delete(ScannedPage page, int number, int total) async {
    final ok = await showConfirmDialog(
      context,
      title: '¿Eliminar página $number?',
      message: 'La imagen se borrará del dispositivo.',
    );
    if (!ok || !mounted) return;
    final pages = ref.read(documentProvider(widget.documentId)).value?.pages ?? const <ScannedPage>[];
    final i = pages.indexWhere((p) => p.id == page.id);
    final neighbor = [
      if (i > 0) pages[i - 1],
      if (i >= 0 && i + 1 < pages.length) pages[i + 1],
    ];
    final r = await _actions.deletePage(page.id);
    if (!mounted) return;
    showResult(context, r, success: 'Página eliminada');
    if (!r.isSuccess) return;
    if (total <= 1 || neighbor.isEmpty) {
      Navigator.of(context).maybePop();
    } else {
      setState(() => _pageId = neighbor.first.id);
    }
  }

  /// Ejecuta una edición de página (procesado en isolate) y la persiste.
  /// [task] devuelve `null` si el usuario cancela.
  Future<bool> _pageTask(
    String? progress,
    Future<ScannedPage?> Function() task, {
    String? success,
  }) async {
    if (_busy) return false;
    setState(() => _busy = true);
    if (progress != null) showProgressSnack(context, progress);
    try {
      final updated = await task();
      if (!mounted) return false;
      if (updated == null) {
        hideSnack(context);
        return false;
      }
      final r = await _actions.updatePage(updated);
      if (mounted) showResult(context, r, success: success);
      return r.isSuccess;
    } catch (e) {
      if (mounted) showAppSnack(context, errorMessage(e), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final doc = ref.watch(documentProvider(widget.documentId));
    final d = doc.value;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: doc.hasError
            ? Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: ErrorBlock(message: errorMessage(doc.error!)),
              )
            : const LoadingBlock(),
      );
    }
    final pages = d.pages;
    if (pages.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Symbols.description,
          title: 'Sin páginas',
          message: 'Este documento ya no tiene páginas.',
        ),
      );
    }
    var index = pages.indexWhere((p) => p.id == _pageId);
    if (index < 0) index = 0;
    final page = pages[index];
    final pager = _pager ??= PageController(initialPage: index);

    // Decodifica a la resolución de la pantalla, nunca el archivo completo.
    final mq = MediaQuery.of(context);
    final decodeWidth = math.min(2048, (mq.size.width * mq.devicePixelRatio).round());

    return Scaffold(
      backgroundColor: AppColors.surfaceContainerLow,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Página ${index + 1} de ${pages.length}'),
            Text(
              d.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Eliminar página ${index + 1}',
            onPressed: _busy ? null : () => _delete(page, index + 1, pages.length),
            icon: const Icon(Symbols.delete, color: AppColors.error),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: pager,
              itemCount: pages.length,
              onPageChanged: (i) => setState(() => _pageId = pages[i].id),
              itemBuilder: (_, i) => InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: DecoratedBox(
                      decoration: const BoxDecoration(boxShadow: AppShadows.card),
                      child: PageImage(
                        key: ValueKey(pages[i].displayImagePath),
                        path: pages[i].displayImagePath,
                        fit: BoxFit.contain,
                        cacheWidth: decodeWidth,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: StatusBadge(
              label: page.filter.label,
              icon: filterIcon(page.filter),
              foreground: AppColors.primary,
              background: AppColors.primaryFixed,
            ),
          ),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
        ],
      ),
      bottomNavigationBar: EditorToolbar(
        enabled: !_busy,
        tools: [
          EditorTool(Symbols.crop, 'Recortar', () => _crop(page)),
          EditorTool(Symbols.rotate_right, 'Girar', () => _rotate(page)),
          EditorTool(Symbols.auto_fix_high, 'Filtros', () => _chooseFilter(page)),
          EditorTool(
            Symbols.text_fields,
            'OCR',
            () => showOcrSheet(context, documentId: d.id, pageId: page.id),
          ),
          EditorTool(Symbols.ink_eraser, 'Censurar', () => _redact(d, page, index)),
          EditorTool(Symbols.edit_note, 'Rellenar', () => _fill(page, index)),
          EditorTool(Symbols.draw, 'Firmar', () => _sign(d, page, index), primary: true),
        ],
      ),
    );
  }
}

IconData filterIcon(ScanFilterType f) => switch (f) {
      ScanFilterType.original => Symbols.image,
      ScanFilterType.magicColor => Symbols.auto_awesome,
      ScanFilterType.enhanced => Symbols.hdr_auto,
      ScanFilterType.grayscale => Symbols.filter_b_and_w,
      ScanFilterType.blackAndWhite => Symbols.contrast,
    };

/// Botón de la barra inferior del editor.
class EditorTool {
  const EditorTool(this.icon, this.label, this.onTap, {this.primary = false, this.semanticLabel});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;
  final String? semanticLabel;
}

/// Barra inferior de herramientas con etiquetas completas (sin recortes).
class EditorToolbar extends StatelessWidget {
  const EditorToolbar({super.key, required this.tools, this.enabled = true});

  final List<EditorTool> tools;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    Widget tool(EditorTool t) {
      final fg = t.primary
          ? AppColors.onPrimary
          : (enabled ? AppColors.onSurface : AppColors.outlineVariant);
      return Expanded(
        child: Semantics(
          button: true,
          label: t.semanticLabel ?? t.label,
          excludeSemantics: true,
          child: InkResponse(
            onTap: enabled ? t.onTap : null,
            radius: 28,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 34,
                  decoration: BoxDecoration(
                    color: t.primary ? AppColors.brandBlue : AppColors.surfaceContainerLow,
                    borderRadius: AppRadius.lgAll,
                    boxShadow: t.primary ? AppShadows.primaryGlow : null,
                  ),
                  child: Icon(
                    t.icon,
                    size: 20,
                    color: t.primary ? fg : (enabled ? AppColors.primary : fg),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    t.label,
                    maxLines: 1,
                    style: AppTypography.labelSm.copyWith(
                      color: t.primary ? AppColors.brandBlue : fg,
                      fontWeight: t.primary ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 76,
          child: Row(children: [for (final t in tools) tool(t)]),
        ),
      ),
    );
  }
}

/// Proporción (ancho/alto) de una imagen en disco sin decodificarla entera.
Future<double> imageAspectRatio(String path) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final ratio = descriptor.height == 0 ? 210 / 297 : descriptor.width / descriptor.height;
    descriptor.dispose();
    buffer.dispose();
    return ratio;
  } catch (_) {
    return 210 / 297;
  }
}
