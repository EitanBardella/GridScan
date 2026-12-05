import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/exceptions.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/services/pdf_toolkit.dart';
import '../../data/services/processing_service.dart';
import '../../domain/domain.dart';
import '../providers/document_providers.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/dialogs.dart';
import '../widgets/modal_routes.dart';
import '../widgets/feedback.dart';
import '../widgets/ocr_sheet.dart';
import '../widgets/pdf_delivery.dart';
import '../widgets/pdf_export_sheet.dart' show OptionGroup, TargetSizeControl, megabytes;
import 'signature_screen.dart';

/// PDF de entrada de una herramienta (archivo externo o documento de la app).
class PickedPdf {
  PickedPdf({required this.name, required this.bytes, this.password, required this.pageCount});

  final String name;
  final Uint8List bytes;

  /// Contraseña de apertura si el PDF está cifrado.
  final String? password;
  final int pageCount;

  String get baseName => p.basenameWithoutExtension(name);
}

// -----------------------------------------------------------------------------
// Selección de PDFs
// -----------------------------------------------------------------------------

/// Pregunta el origen y devuelve los PDFs elegidos (vacío si se cancela).
Future<List<PickedPdf>> pickPdfs(BuildContext context, WidgetRef ref, {bool multiple = false}) async {
  final source = await showActionSheet<String>(
    context,
    title: multiple ? 'Elegir PDFs' : 'Elegir PDF',
    subtitle: 'Archivos del dispositivo o documentos escaneados',
    children: (sheet) => [
      SheetAction(
        icon: Symbols.folder_open,
        label: 'Archivos del dispositivo',
        onTap: () => Navigator.pop(sheet, 'device'),
      ),
      SheetAction(
        icon: Symbols.document_scanner,
        label: 'Documentos de GridScan',
        onTap: () => Navigator.pop(sheet, 'app'),
      ),
    ],
  );
  if (source == null || !context.mounted) return const [];
  return source == 'device'
      ? _pickFromDevice(context, ref, multiple: multiple)
      : _pickFromApp(context, ref, multiple: multiple);
}

Future<List<PickedPdf>> _pickFromDevice(BuildContext context, WidgetRef ref, {required bool multiple}) async {
  final List<PlatformFile> files;
  try {
    files = multiple
        ? await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf'])
        : [?await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf'])];
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'No se pudo abrir el selector: ${errorMessage(e)}', error: true);
    return const [];
  }
  final out = <PickedPdf>[];
  for (final f in files) {
    if (!context.mounted) break;
    final Uint8List bytes;
    try {
      bytes = await f.readAsBytes();
    } catch (e) {
      if (context.mounted) showAppSnack(context, 'No se pudo leer "${f.name}"', error: true);
      continue;
    }
    if (!context.mounted) break;
    final picked = await _unlock(context, ref, f.name, bytes);
    if (picked != null) out.add(picked);
  }
  return out;
}

/// Selector del sistema para un único PDF externo (ya desbloqueado).
Future<PickedPdf?> pickDevicePdf(BuildContext context, WidgetRef ref) async =>
    (await _pickFromDevice(context, ref, multiple: false)).firstOrNull;

/// Comprueba el PDF y, si está cifrado, pide la contraseña.
Future<PickedPdf?> unlockPdf(BuildContext context, WidgetRef ref, String name, Uint8List bytes) =>
    _unlock(context, ref, name, bytes);

Future<PickedPdf?> _unlock(BuildContext context, WidgetRef ref, String name, Uint8List bytes) async {
  final engine = ref.read(pdfEngineProvider);
  String? password;
  while (true) {
    try {
      final pages = await engine.pageCount(bytes, password: password);
      return PickedPdf(name: name, bytes: bytes, password: password, pageCount: pages);
    } on PdfPasswordException catch (e) {
      if (!context.mounted) return null;
      password = await showPasswordDialog(
        context,
        title: '"$name" está protegido',
        message: password == null ? 'Introduce la contraseña para abrirlo.' : e.message,
        confirmLabel: 'Abrir',
      );
      if (password == null) return null;
    } catch (e) {
      if (context.mounted) showAppSnack(context, '"$name": ${errorMessage(e)}', error: true);
      return null;
    }
  }
}

Future<List<PickedPdf>> _pickFromApp(BuildContext context, WidgetRef ref, {required bool multiple}) async {
  final docs = await pickAppDocuments(context, ref, multiple: multiple);
  if (docs.isEmpty || !context.mounted) return const [];
  final engine = ref.read(pdfEngineProvider);
  final out = await runTask(context, 'Preparando documentos…', () async {
    return [
      for (final d in docs)
        PickedPdf(
          name: safeFileName(d.title),
          bytes: await engine.buildDocumentPdf(d, const PdfExportOptions()),
          pageCount: d.pageCount,
        ),
    ];
  });
  return out ?? const [];
}

/// Lista de documentos escaneados para elegir uno o varios.
Future<List<DocumentProject>> pickAppDocuments(BuildContext context, WidgetRef ref, {bool multiple = false}) async {
  final result = await showSettledSheet<List<DocumentProject>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _DocumentPickerSheet(multiple: multiple),
  );
  return result ?? const [];
}

class _DocumentPickerSheet extends ConsumerStatefulWidget {
  const _DocumentPickerSheet({required this.multiple});
  final bool multiple;

  @override
  ConsumerState<_DocumentPickerSheet> createState() => _DocumentPickerSheetState();
}

class _DocumentPickerSheetState extends ConsumerState<_DocumentPickerSheet> {
  final List<DocumentProject> _selected = [];

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(documentsProvider(allDocumentsQuery));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.xs),
            child: Text(widget.multiple ? 'Elegir documentos' : 'Elegir documento',
                style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
          ),
          Expanded(
            child: docs.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(errorMessage(e))),
              data: (list) {
                final usable = list.where((d) => !d.isEmpty).toList();
                if (usable.isEmpty) {
                  return Center(
                    child: Text('No hay documentos escaneados',
                        style: AppTypography.bodyMd.copyWith(color: AppColors.onSurfaceVariant)),
                  );
                }
                return ListView.builder(
                  controller: scroll,
                  itemCount: usable.length,
                  itemBuilder: (_, i) {
                    final d = usable[i];
                    final order = _selected.indexOf(d);
                    return ListTile(
                      leading: const Icon(Symbols.description, color: AppColors.primary),
                      title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(Formatters.pageCount(d.pageCount)),
                      trailing: widget.multiple
                          ? (order < 0
                              ? const Icon(Symbols.radio_button_unchecked, color: AppColors.outline)
                              : CircleAvatar(
                                  radius: 12,
                                  backgroundColor: AppColors.brandBlue,
                                  child: Text('${order + 1}',
                                      style: AppTypography.labelSm.copyWith(color: AppColors.onPrimary)),
                                ))
                          : const Icon(Symbols.chevron_right),
                      onTap: () {
                        if (!widget.multiple) return Navigator.pop(context, [d]);
                        setState(() => order < 0 ? _selected.add(d) : _selected.remove(d));
                      },
                    );
                  },
                );
              },
            ),
          ),
          if (widget.multiple)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _selected.isEmpty ? null : () => Navigator.pop(context, [..._selected]),
                    child: Text(_selected.isEmpty ? 'Selecciona documentos' : 'Añadir ${_selected.length}'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Diálogo de contraseña. Con [confirm] pide repetirla.
Future<String?> showPasswordDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Aceptar',
  bool confirm = false,
}) {
  return showSettledDialog<String>(
    context: context,
    builder: (_) => _PasswordDialog(title: title, message: message, confirmLabel: confirmLabel, confirm: confirm),
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.title, this.message, required this.confirmLabel, required this.confirm});

  final String title;
  final String? message;
  final String confirmLabel;
  final bool confirm;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _submit() {
    if (_a.text.isEmpty) return setState(() => _error = 'Escribe la contraseña');
    if (widget.confirm && _a.text.length < 4) return setState(() => _error = 'Usa al menos 4 caracteres');
    if (widget.confirm && _a.text != _b.text) return setState(() => _error = 'Las contraseñas no coinciden');
    Navigator.pop(context, _a.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.message != null) ...[Text(widget.message!), const SizedBox(height: AppSpacing.sm)],
          TextField(
            controller: _a,
            autofocus: true,
            obscureText: _obscure,
            onSubmitted: (_) => widget.confirm ? null : _submit(),
            decoration: InputDecoration(
              labelText: 'Contraseña',
              errorText: widget.confirm ? null : _error,
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Symbols.visibility : Symbols.visibility_off),
              ),
            ),
          ),
          if (widget.confirm)
            TextField(
              controller: _b,
              obscureText: _obscure,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: 'Repetir contraseña', errorText: _error),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Herramientas
// -----------------------------------------------------------------------------

/// Unir PDFs: lista ordenable de entradas.
Future<void> runMergeTool(BuildContext context, WidgetRef ref) async {
  final picked = await pickPdfs(context, ref, multiple: true);
  if (picked.isEmpty || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PdfMergeScreen(initial: picked)),
  );
}

/// Dividir / extraer páginas por intervalos.
Future<void> runSplitTool(BuildContext context, WidgetRef ref, {PickedPdf? input}) async {
  final pdf = input ?? (await pickPdfs(context, ref)).firstOrNull;
  if (pdf == null || !context.mounted) return;
  final ranges = await showTextInputDialog(
    context,
    title: 'Extraer páginas',
    label: 'Páginas (1-${pdf.pageCount}), p. ej. 1-3, 5',
    initialValue: pdf.pageCount > 1 ? '1-${(pdf.pageCount / 2).ceil()}' : '1',
    confirmLabel: 'Extraer',
  );
  if (ranges == null || !context.mounted) return;
  final List<int> indexes;
  try {
    indexes = PdfToolkit.parsePageRanges(ranges, pdf.pageCount);
  } on ValidationException catch (e) {
    showAppSnack(context, e.message, error: true);
    return;
  }
  final out = await runTask(
    context,
    'Extrayendo ${indexes.length} página(s)…',
    () => ref.read(pdfEngineProvider).extractPages(pdf.bytes, indexes, password: pdf.password),
  );
  if (out == null || !context.mounted) return;
  await showPdfResultSheet(
    context,
    ref,
    bytes: out,
    fileName: '${pdf.baseName} (páginas $ranges).pdf'.replaceAll(RegExp(r'[,;]\s*'), ' '),
    title: 'Páginas extraídas',
    detail: Formatters.pageCount(indexes.length),
  );
}

/// Comprimir PDF mostrando el ahorro.
Future<void> runCompressTool(BuildContext context, WidgetRef ref, {PickedPdf? input}) async {
  final pdf = input ?? (await pickPdfs(context, ref)).firstOrNull;
  if (pdf == null || !context.mounted) return;
  final engine = ref.read(pdfEngineProvider);
  final choice = await showSettledSheet<Object>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _CompressLevelSheet(pdf: pdf, canRasterize: engine.canRasterize),
  );
  if (choice == null || !context.mounted) return;
  // Nivel predefinido o peso objetivo en bytes.
  final target = choice is int ? choice : null;
  final result = await runTask(
    context,
    target == null ? 'Comprimiendo PDF…' : 'Ajustando a ${Formatters.fileSize(target)}…',
    () => target == null
        ? engine.compress(pdf.bytes, level: choice as PdfQuality, password: pdf.password)
        : engine.compressToTarget(pdf.bytes, targetBytes: target, password: pdf.password),
  );
  if (result == null || !context.mounted) return;
  if (target != null && result.compressedSize > target) {
    showAppSnack(
      context,
      'No se pudo bajar de ${Formatters.fileSize(result.compressedSize)}: es la versión más liviana posible',
      icon: Symbols.info,
    );
  }
  if (!result.improved) {
    showAppSnack(context, 'El PDF ya estaba optimizado: no se pudo reducir más', icon: Symbols.info);
    return;
  }
  await showPdfResultSheet(
    context,
    ref,
    bytes: result.bytes,
    fileName: '${pdf.baseName} (comprimido).pdf',
    title: 'Ahorro: ${(result.savedRatio * 100).round()} %',
    detail: savingsLabel(result.originalSize, result.compressedSize),
  );
}

class _CompressLevelSheet extends StatefulWidget {
  const _CompressLevelSheet({required this.pdf, required this.canRasterize});
  final PickedPdf pdf;
  final bool canRasterize;

  @override
  State<_CompressLevelSheet> createState() => _CompressLevelSheetState();
}

class _CompressLevelSheetState extends State<_CompressLevelSheet> {
  PdfQuality _level = PdfQuality.medium;
  bool _useTarget = false;
  double _targetMb = TargetSizeControl.quick;

  String get _caption => switch (_level) {
        PdfQuality.high => 'Sin pérdida: reescribe y comprime la estructura del PDF.',
        _ when !widget.canRasterize => 'En este dispositivo solo está disponible la compresión sin pérdida.',
        PdfQuality.medium => 'Recomprime cada página como imagen a ${PdfQuality.medium.rasterDpi.round()} ppp. El texto deja de ser seleccionable.',
        PdfQuality.low => 'Máxima reducción (${PdfQuality.low.rasterDpi.round()} ppp), ideal para trámites. El texto deja de ser seleccionable.',
      };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, 0, AppSpacing.md, AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Comprimir PDF', style: AppTypography.headlineSm.copyWith(color: AppColors.onSurface)),
            Text(
              '${widget.pdf.name}${Formatters.separator}${Formatters.fileSize(widget.pdf.bytes.length)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.metadata.copyWith(color: AppColors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.md),
            if (!_useTarget) ...[
              OptionGroup<PdfQuality>(
                label: 'Calidad',
                values: PdfQuality.values,
                selected: _level,
                labelOf: (q) => q.label,
                onChanged: (q) => setState(() => _level = q),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(_caption, style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant)),
            ],
            if (widget.canRasterize)
              TargetSizeControl(
                enabled: _useTarget,
                megabytes: _targetMb,
                onEnabledChanged: (v) => setState(() => _useTarget = v),
                onChanged: (v) => setState(() => _targetMb = v),
              ),
            if (_useTarget)
              Text(
                'Las páginas se convierten en imágenes: el texto deja de ser seleccionable.',
                style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant),
              ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop<Object>(context, _useTarget ? megabytes(_targetMb) : _level),
                icon: const Icon(Symbols.compress),
                label: const Text('Comprimir'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Proteger PDF con contraseña (AES-256).
Future<void> runProtectTool(BuildContext context, WidgetRef ref, {PickedPdf? input}) async {
  final pdf = input ?? (await pickPdfs(context, ref)).firstOrNull;
  if (pdf == null || !context.mounted) return;
  final password = await showPasswordDialog(
    context,
    title: 'Proteger "${pdf.baseName}"',
    message: 'Se pedirá esta contraseña al abrir el PDF (AES-256). Las páginas se guardan como imágenes nítidas y el texto sigue siendo buscable. Se permite imprimir; copiar y editar quedan restringidos.',
    confirmLabel: 'Proteger',
    confirm: true,
  );
  if (password == null || !context.mounted) return;
  final out = await runTask(
    context,
    'Cifrando PDF…',
    () => ref.read(pdfEngineProvider).protect(pdf.bytes, password: password, currentPassword: pdf.password),
  );
  if (out == null || !context.mounted) return;
  await showPdfResultSheet(
    context,
    ref,
    bytes: out,
    fileName: '${pdf.baseName} (protegido).pdf',
    title: 'PDF protegido',
    detail: 'AES-256',
    protected: true,
  );
}

/// Reordenar / eliminar páginas.
Future<void> runReorderTool(BuildContext context, WidgetRef ref, {PickedPdf? input}) async {
  final pdf = input ?? (await pickPdfs(context, ref)).firstOrNull;
  if (pdf == null || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PdfReorderScreen(pdf: pdf)),
  );
}

/// Firmar un PDF existente con la firma manuscrita.
Future<void> runSignPdfTool(BuildContext context, WidgetRef ref, {PickedPdf? input}) async {
  final pdf = input ?? (await pickPdfs(context, ref)).firstOrNull;
  if (pdf == null || !context.mounted) return;
  var pageIndex = pdf.pageCount - 1;
  if (pdf.pageCount > 1) {
    final answer = await showTextInputDialog(
      context,
      title: '¿En qué página firmar?',
      label: 'Página (1-${pdf.pageCount})',
      initialValue: '${pdf.pageCount}',
      confirmLabel: 'Continuar',
    );
    final n = int.tryParse(answer ?? '');
    if (answer == null || !context.mounted) return;
    if (n == null || n < 1 || n > pdf.pageCount) {
      showAppSnack(context, 'Indica una página entre 1 y ${pdf.pageCount}', error: true);
      return;
    }
    pageIndex = n - 1;
  }
  final signature = await pickSignature(context);
  if (signature == null || !context.mounted) return;
  final engine = ref.read(pdfEngineProvider);
  final sizes = await runTask(context, 'Leyendo PDF…', () => engine.pageSizes(pdf.bytes, password: pdf.password));
  if (sizes == null || !context.mounted) return;
  final size = sizes[pageIndex];
  final placement = await Navigator.of(context).push(
    MaterialPageRoute<StampPlacement>(
      builder: (_) => SignaturePlacementScreen(
        signature: signature,
        pageAspectRatio: size.width / size.height,
        pageLabel: 'Firmar página ${pageIndex + 1} de ${pdf.pageCount}',
      ),
    ),
  );
  if (placement == null || !context.mounted) return;
  final out = await runTask(
    context,
    'Estampando firma…',
    () => engine.stampImage(pdf.bytes, signature.png,
        pageIndex: pageIndex, placement: placement, password: pdf.password),
  );
  if (out == null || !context.mounted) return;
  await showPdfResultSheet(
    context,
    ref,
    bytes: out,
    fileName: '${pdf.baseName} (firmado).pdf',
    title: 'PDF firmado',
    detail: 'Página ${pageIndex + 1}',
    protected: pdf.password != null,
  );
}

/// PDF a JPG: comparte una imagen por página.
Future<void> runPdfToJpgTool(BuildContext context, WidgetRef ref, {PickedPdf? input}) async {
  final pdf = input ?? (await pickPdfs(context, ref)).firstOrNull;
  if (pdf == null || !context.mounted) return;
  final images = await runTask(
    context,
    'Convirtiendo ${Formatters.pageCount(pdf.pageCount)}…',
    () => ref.read(pdfEngineProvider).toJpegs(pdf.bytes),
  );
  if (images == null || !context.mounted) return;
  final processing = ref.read(processingServiceProvider);
  try {
    final paths = [
      for (final (i, bytes) in images.indexed)
        await processing.writeShareFile('${pdf.baseName}_${i + 1}.jpg', bytes),
    ];
    if (!context.mounted) return;
    await shareFiles(context, paths, mimeType: 'image/jpeg');
  } catch (e) {
    if (context.mounted) showAppSnack(context, errorMessage(e), error: true);
  }
}

/// Extraer texto (OCR) de un documento escaneado.
Future<void> runOcrTool(BuildContext context, WidgetRef ref) async {
  final doc = (await pickAppDocuments(context, ref)).firstOrNull;
  if (doc == null || !context.mounted) return;
  await showOcrSheet(context, documentId: doc.id, pageId: doc.pages.first.id);
}

// -----------------------------------------------------------------------------
// Pantallas
// -----------------------------------------------------------------------------

class PdfMergeScreen extends ConsumerStatefulWidget {
  const PdfMergeScreen({super.key, required this.initial});
  final List<PickedPdf> initial;

  @override
  ConsumerState<PdfMergeScreen> createState() => _PdfMergeScreenState();
}

class _PdfMergeScreenState extends ConsumerState<PdfMergeScreen> {
  late final List<PickedPdf> _items = [...widget.initial];

  Future<void> _add() async {
    final more = await pickPdfs(context, ref, multiple: true);
    if (more.isNotEmpty && mounted) setState(() => _items.addAll(more));
  }

  Future<void> _merge() async {
    final out = await runTask(
      context,
      'Uniendo ${_items.length} PDFs…',
      () => ref.read(pdfEngineProvider).merge(
            [for (final i in _items) i.bytes],
            passwords: [for (final i in _items) i.password],
          ),
    );
    if (out == null || !mounted) return;
    final pages = _items.fold<int>(0, (s, i) => s + i.pageCount);
    await showPdfResultSheet(
      context,
      ref,
      bytes: out,
      fileName: '${_items.first.baseName} (unido).pdf',
      title: 'PDFs unidos',
      detail: Formatters.pageCount(pages),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Unir PDF'),
        actions: [IconButton(tooltip: 'Añadir PDF', onPressed: _add, icon: const Icon(Symbols.add))],
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.all(AppSpacing.md),
        header: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text('Arrastra para cambiar el orden de unión.',
              style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant)),
        ),
        itemCount: _items.length,
        onReorderItem: (o, n) => setState(() => _items.insert(n, _items.removeAt(o))),
        itemBuilder: (_, i) {
          final item = _items[i];
          return Card(
            key: ObjectKey(item),
            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.primaryFixed,
                child: Text('${i + 1}', style: AppTypography.labelLg.copyWith(color: AppColors.primary)),
              ),
              title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                  '${Formatters.pageCount(item.pageCount)}${Formatters.separator}${Formatters.fileSize(item.bytes.length)}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Quitar ${item.name}',
                    onPressed: () => setState(() => _items.removeAt(i)),
                    icon: const Icon(Symbols.close, color: AppColors.outline),
                  ),
                  ReorderableDragStartListener(index: i, child: const Icon(Symbols.drag_indicator)),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: FilledButton.icon(
            onPressed: _items.length < 2 ? null : _merge,
            icon: const Icon(Symbols.call_merge),
            label: Text(_items.length < 2 ? 'Añade al menos 2 PDFs' : 'Unir ${_items.length} PDFs'),
          ),
        ),
      ),
    );
  }
}

class PdfReorderScreen extends ConsumerStatefulWidget {
  const PdfReorderScreen({super.key, required this.pdf});
  final PickedPdf pdf;

  @override
  ConsumerState<PdfReorderScreen> createState() => _PdfReorderScreenState();
}

class _PdfReorderScreenState extends ConsumerState<PdfReorderScreen> {
  late final List<int> _order = [for (var i = 0; i < widget.pdf.pageCount; i++) i];

  bool get _unchanged =>
      _order.length == widget.pdf.pageCount && [for (var i = 0; i < _order.length; i++) _order[i] == i].every((b) => b);

  Future<void> _save() async {
    final out = await runTask(
      context,
      'Generando PDF…',
      () => ref.read(pdfEngineProvider).extractPages(widget.pdf.bytes, _order, password: widget.pdf.password),
    );
    if (out == null || !mounted) return;
    await showPdfResultSheet(
      context,
      ref,
      bytes: out,
      fileName: '${widget.pdf.baseName} (reordenado).pdf',
      title: 'Páginas reordenadas',
      detail: Formatters.pageCount(_order.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.pdf.baseName, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.all(AppSpacing.md),
        header: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Text('Arrastra para mover páginas o quítalas del resultado.',
              style: AppTypography.bodySm.copyWith(color: AppColors.onSurfaceVariant)),
        ),
        itemCount: _order.length,
        onReorderItem: (o, n) => setState(() => _order.insert(n, _order.removeAt(o))),
        itemBuilder: (_, i) {
          final page = _order[i];
          return Card(
            key: ValueKey(page),
            margin: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: ListTile(
              leading: const Icon(Symbols.article, color: AppColors.primary),
              title: Text('Página ${page + 1}'),
              subtitle: Text('Posición ${i + 1}'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Quitar página ${page + 1}',
                    onPressed: _order.length <= 1 ? null : () => setState(() => _order.removeAt(i)),
                    icon: const Icon(Symbols.delete, color: AppColors.error),
                  ),
                  ReorderableDragStartListener(index: i, child: const Icon(Symbols.drag_indicator)),
                ],
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: FilledButton.icon(
            onPressed: _unchanged ? null : _save,
            icon: const Icon(Symbols.save),
            label: const Text('Guardar nuevo PDF'),
          ),
        ),
      ),
    );
  }
}
