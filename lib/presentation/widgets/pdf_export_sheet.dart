import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/services/processing_service.dart';
import '../../domain/domain.dart';
import '../providers/document_providers.dart';
import '../providers/scan_session_provider.dart';
import '../providers/settings_provider.dart';
import 'feedback.dart';
import 'pdf_delivery.dart';
import 'modal_routes.dart';

/// Hoja "Exportar PDF": tamaño de hoja, calidad y contraseña opcional.
Future<PdfExportOptions?> showPdfExportOptionsSheet(
  BuildContext context, {
  required String title,
  required int pageCount,
  String confirmLabel = 'Exportar PDF',
}) {
  return showSettledSheet<PdfExportOptions>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ExportOptionsSheet(title: title, pageCount: pageCount, confirmLabel: confirmLabel),
  );
}

/// Exporta [d] a PDF con las opciones elegidas, guarda la ruta en el
/// documento y ofrece compartir, guardar o imprimir.
Future<void> exportDocument(BuildContext context, WidgetRef ref, DocumentProject d) async {
  if (d.isEmpty) {
    showAppSnack(context, 'El documento no tiene páginas', error: true);
    return;
  }
  final options = await showPdfExportOptionsSheet(context, title: d.title, pageCount: d.pageCount);
  if (options == null || !context.mounted) return;
  final export = await _export(context, ref, d, options);
  if (export == null || !context.mounted) return;
  final target = options.targetSizeBytes;
  if (target != null && export.sizeBytes > target) {
    showAppSnack(
      context,
      'No se pudo bajar de ${Formatters.fileSize(export.sizeBytes)}: es la versión más liviana posible',
      icon: Symbols.info,
    );
  }
  await showPdfResultSheet(
    context,
    ref,
    bytes: export.bytes,
    fileName: export.fileName,
    title: 'PDF listo',
    detail: Formatters.pageCount(d.pageCount),
    protected: export.isProtected,
  );
}

/// Comparte el último PDF exportado o, si no existe, lo genera con las
/// opciones por defecto.
Future<void> shareDocument(BuildContext context, WidgetRef ref, DocumentProject d) async {
  if (d.isEmpty) {
    showAppSnack(context, 'El documento no tiene páginas', error: true);
    return;
  }
  final existing = d.pdfPath;
  if (existing != null && await File(existing).exists()) {
    final bytes = await File(existing).readAsBytes();
    if (context.mounted) await shareFile(context, ref, bytes: bytes, fileName: safeFileName(d.title));
    return;
  }
  if (!context.mounted) return;
  final options = PdfExportOptions(pageSize: ref.read(settingsProvider).defaultPageSize);
  final export = await _export(context, ref, d, options);
  if (export == null || !context.mounted) return;
  await shareFile(context, ref, bytes: export.bytes, fileName: export.fileName);
}

Future<PdfExport?> _export(BuildContext context, WidgetRef ref, DocumentProject d, PdfExportOptions options) async {
  final export = await runTask(
    context,
    'Generando PDF…',
    () => ref.read(processingServiceProvider).exportPdf(d, options),
  );
  if (export == null || !context.mounted) return null;
  final r = await ref.read(documentActionsProvider).save(
        d.copyWith(pdfPath: export.path, pdfSizeBytes: export.sizeBytes, isEncrypted: export.isProtected),
      );
  if (context.mounted && r.isFailed) showResult(context, r);
  return export;
}

class _ExportOptionsSheet extends ConsumerStatefulWidget {
  const _ExportOptionsSheet({required this.title, required this.pageCount, required this.confirmLabel});

  final String title;
  final int pageCount;
  final String confirmLabel;

  @override
  ConsumerState<_ExportOptionsSheet> createState() => _ExportOptionsSheetState();
}

class _ExportOptionsSheetState extends ConsumerState<_ExportOptionsSheet> {
  // Valor inicial: Ajustes → Tamaño de página predeterminado.
  late PdfPageSize _size = ref.read(settingsProvider).defaultPageSize;
  PdfQuality _quality = PdfQuality.high;
  bool _protect = false;
  bool _obscure = true;
  bool _useTarget = false;
  double _targetMb = 2;
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (_protect && _password.text.length < 4) {
      setState(() => _error = 'Usa al menos 4 caracteres');
      return;
    }
    Navigator.pop(
      context,
      PdfExportOptions(
        pageSize: _size,
        quality: _quality,
        password: _protect ? _password.text : null,
        targetSizeBytes: _useTarget ? megabytes(_targetMb) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md + insets),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
              Text(
                '${Formatters.pageCount(widget.pageCount)}${Formatters.separator}Exportar a PDF',
                style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
              ),
              const SizedBox(height: AppSpacing.md),
              OptionGroup<PdfPageSize>(
                label: 'Tamaño de hoja',
                values: PdfPageSize.values,
                selected: _size,
                labelOf: (v) => v.label,
                onChanged: (v) => setState(() => _size = v),
              ),
              const SizedBox(height: AppSpacing.md),
              if (!_useTarget) ...[
                OptionGroup<PdfQuality>(
                  label: 'Calidad',
                  values: PdfQuality.values,
                  selected: _quality,
                  labelOf: (v) => v.label,
                  onChanged: (v) => setState(() => _quality = v),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _quality.caption,
                    style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
                  ),
                ),
              ],
              TargetSizeControl(
                enabled: _useTarget,
                megabytes: _targetMb,
                onEnabledChanged: (v) => setState(() => _useTarget = v),
                onChanged: (v) => setState(() => _targetMb = v),
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _protect,
                onChanged: (v) => setState(() {
                  _protect = v;
                  _error = null;
                }),
                secondary: const Icon(Symbols.lock, color: AppColors.primary),
                title: Text('Contraseña de apertura',
                    style: AppTypography.bodyLg.copyWith(color: AppColors.onSurface, fontWeight: FontWeight.w500)),
                subtitle: Text('Cifrado AES-256',
                    style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant)),
              ),
              if (_protect)
                TextField(
                  controller: _password,
                  autofocus: true,
                  obscureText: _obscure,
                  onSubmitted: (_) => _submit(),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    errorText: _error,
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(_obscure ? Symbols.visibility : Symbols.visibility_off),
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submit,
                  icon: const Icon(Symbols.picture_as_pdf),
                  label: Text(widget.confirmLabel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bytes de [mb] megabytes (1 MB = 1024 × 1024).
int megabytes(double mb) => (mb * 1024 * 1024).round();

/// Interruptor "Tamaño máximo objetivo" con deslizador de 0,5 a 10 MB y
/// acceso rápido a 2 MB (trámites).
class TargetSizeControl extends StatelessWidget {
  const TargetSizeControl({
    super.key,
    required this.enabled,
    required this.megabytes,
    required this.onEnabledChanged,
    required this.onChanged,
  });

  static const double min = 0.5, max = 10, quick = 2;

  final bool enabled;
  final double megabytes;
  final ValueChanged<bool> onEnabledChanged;
  final ValueChanged<double> onChanged;

  static String format(double mb) => '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: enabled,
          onChanged: onEnabledChanged,
          secondary: const Icon(Symbols.scale, color: AppColors.primary),
          title: Text('Tamaño máximo objetivo',
              style: AppTypography.bodyLg.copyWith(color: AppColors.onSurface, fontWeight: FontWeight.w500)),
          subtitle: Text(
            enabled ? 'Ajusta la calidad hasta pesar menos de ${format(megabytes)}' : 'Para portales con límite de peso',
            style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
          ),
        ),
        if (enabled)
          Row(
            children: [
              Expanded(
                child: Slider(
                  value: megabytes.clamp(min, max),
                  min: min,
                  max: max,
                  divisions: 19,
                  label: format(megabytes),
                  semanticFormatterCallback: format,
                  onChanged: onChanged,
                ),
              ),
              ChoiceChip(
                label: const Text('2 MB'),
                tooltip: 'Trámites',
                selected: megabytes == quick,
                onSelected: (_) => onChanged(quick),
                showCheckmark: false,
                selectedColor: AppColors.primaryFixed,
              ),
            ],
          ),
      ],
    );
  }
}

/// Grupo de opciones excluyentes en forma de chips.
class OptionGroup<T> extends StatelessWidget {
  const OptionGroup({
    super.key,
    required this.label,
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  final String label;
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(),
            style: AppTypography.labelMd.copyWith(color: AppColors.onSurfaceVariant, letterSpacing: 1.1)),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final v in values)
              ChoiceChip(
                label: Text(labelOf(v)),
                selected: v == selected,
                onSelected: (_) => onChanged(v),
                showCheckmark: false,
                selectedColor: AppColors.primaryFixed,
                labelStyle: AppTypography.labelLg.copyWith(
                  color: v == selected ? AppColors.primary : AppColors.onSurfaceVariant,
                ),
                side: BorderSide(color: v == selected ? AppColors.brandBlue : AppColors.border),
                shape: const RoundedRectangleBorder(borderRadius: AppRadius.pill),
              ),
          ],
        ),
      ],
    );
  }
}
