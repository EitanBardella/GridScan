import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../data/services/ocr_engine_service.dart';
import '../../data/services/processing_service.dart' show safeFileName;
import '../../domain/domain.dart';
import '../providers/document_providers.dart';
import '../providers/scan_session_provider.dart';
import 'feedback.dart';
import 'pdf_delivery.dart';
import 'smart_actions.dart';
import 'modal_routes.dart';

/// Alcance de la hoja de OCR.
enum OcrScope { page, document }

/// Muestra el texto reconocido de [pageId] o de todo el documento. Si la
/// página aún no tiene OCR, lo ejecuta al abrir.
Future<void> showOcrSheet(
  BuildContext context, {
  required String documentId,
  required String pageId,
}) {
  return showSettledSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => OcrSheet(documentId: documentId, pageId: pageId),
  );
}

class OcrSheet extends ConsumerStatefulWidget {
  const OcrSheet({super.key, required this.documentId, required this.pageId});

  final String documentId;
  final String pageId;

  @override
  ConsumerState<OcrSheet> createState() => _OcrSheetState();
}

class _OcrSheetState extends ConsumerState<OcrSheet> {
  OcrScope _scope = OcrScope.page;
  bool _running = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final doc = await ref.read(documentProvider(widget.documentId).future);
      final page = doc.pages.where((p) => p.id == widget.pageId).firstOrNull;
      if (page != null && page.ocrText == null) await _recognize([page]);
    });
  }

  /// Ejecuta el OCR sobre [pages] y persiste el texto en cada una.
  Future<void> _recognize(List<ScannedPage> pages) async {
    if (_running || pages.isEmpty) return;
    setState(() {
      _running = true;
      _error = null;
    });
    final processing = ref.read(processingServiceProvider);
    final actions = ref.read(documentActionsProvider);
    try {
      for (final page in pages) {
        final updated = await processing.recognizeText(page);
        final r = await actions.updatePage(updated);
        if (r.isFailed && mounted) setState(() => _error = 'No se pudo guardar el texto');
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = ref.watch(documentProvider(widget.documentId)).value;
    final pages = doc?.pages ?? const <ScannedPage>[];
    final pageIndex = pages.indexWhere((p) => p.id == widget.pageId);
    final page = pageIndex < 0 ? null : pages[pageIndex];
    final text = switch (_scope) {
      OcrScope.page => page?.ocrText?.trim() ?? '',
      OcrScope.document => OcrEngineService.joinPages(pages),
    };
    final pending = switch (_scope) {
      OcrScope.page => [?page],
      OcrScope.document => pages,
    };
    final title = doc?.title ?? 'Documento';

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Texto reconocido',
                      style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
                ),
                if (_running)
                  const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
            Text(
              'OCR local • sin conexión • alfabeto latino',
              style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<OcrScope>(
              segments: [
                ButtonSegment(
                  value: OcrScope.page,
                  icon: const Icon(Symbols.description, size: 18),
                  label: Text(pageIndex < 0 ? 'Página' : 'Página ${pageIndex + 1}'),
                ),
                const ButtonSegment(
                  value: OcrScope.document,
                  icon: Icon(Symbols.library_books, size: 18),
                  label: Text('Documento'),
                ),
              ],
              selected: {_scope},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _scope = s.first),
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  borderRadius: AppRadius.xlAll,
                  border: Border.all(color: AppColors.border),
                ),
                child: _body(scroll, text, pending),
              ),
            ),
            if (!_running) SmartActionsBar(text: text, padding: const EdgeInsets.only(top: AppSpacing.sm)),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _running || pending.isEmpty ? null : () => _recognize(pending),
                    icon: const Icon(Symbols.document_scanner, size: 18),
                    label: const Text('Releer', maxLines: 1, softWrap: false),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: text.isEmpty
                        ? null
                        : () => saveFileToDevice(
                              context,
                              bytes: utf8.encode(text),
                              fileName: safeFileName(title, extension: 'txt'),
                              mimeType: 'text/plain',
                            ),
                    icon: const Icon(Symbols.download, size: 18),
                    label: const Text('TXT', maxLines: 1, softWrap: false),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: text.isEmpty
                        ? null
                        : () async {
                            await Clipboard.setData(ClipboardData(text: text));
                            if (context.mounted) showAppSnack(context, 'Texto copiado', icon: Symbols.content_copy);
                          },
                    icon: const Icon(Symbols.content_copy, size: 18),
                    label: const Text('Copiar', maxLines: 1, softWrap: false),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(ScrollController scroll, String text, List<ScannedPage> pending) {
    final error = _error;
    if (error != null && text.isEmpty) {
      return _Message(icon: Symbols.error, message: error, color: AppColors.error);
    }
    if (text.isEmpty) {
      if (_running) return const _Message(icon: Symbols.text_fields, message: 'Reconociendo texto…');
      final missing = pending.any((p) => p.ocrText == null);
      return _Message(
        icon: Symbols.text_fields,
        message: missing
            ? 'Aún no se ha reconocido el texto. Pulsa "Releer".'
            : 'No se encontró texto en esta selección.',
      );
    }
    return SingleChildScrollView(
      controller: scroll,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: SelectableText(
        text,
        style: AppTypography.bodyMd.copyWith(color: AppColors.onSurface, height: 1.5),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.message, this.color = AppColors.onSurfaceVariant});

  final IconData icon;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 32, color: color),
              const SizedBox(height: AppSpacing.xs),
              Text(message, textAlign: TextAlign.center, style: AppTypography.bodyMd.copyWith(color: color)),
            ],
          ),
        ),
      );
}
