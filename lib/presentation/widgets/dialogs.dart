import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/result.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/folder_lock_service.dart' show AuthOutcome;
import '../../domain/domain.dart';
import '../providers/core_providers.dart';
import '../providers/document_providers.dart';
import '../providers/folder_providers.dart';
import '../providers/scan_session_provider.dart';
import '../screens/document_detail_screen.dart';
import '../screens/folder_screen.dart';
import 'common.dart';
import 'feedback.dart';
import 'folder_card.dart';
import 'pdf_export_sheet.dart';
import 'modal_routes.dart';

export 'pdf_export_sheet.dart' show exportDocument, shareDocument;

// -----------------------------------------------------------------------------
// Diálogos genéricos
// -----------------------------------------------------------------------------

Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  String initialValue = '',
  String label = 'Nombre',
  String confirmLabel = 'Guardar',
}) {
  // El controlador vive en el State del diálogo: el Future de showDialog
  // completa al hacer pop, pero el TextField sigue montado durante la
  // animación de cierre. Liberarlo antes provocaba "used after being
  // disposed" y, en cascada, el assert `_dependents.isEmpty`.
  return showSettledDialog<String>(
    context: context,
    builder: (_) => _TextInputDialog(
      title: title,
      initialValue: initialValue,
      label: label,
      confirmLabel: confirmLabel,
    ),
  );
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.initialValue,
    required this.label,
    required this.confirmLabel,
  });

  final String title;
  final String initialValue;
  final String label;
  final String confirmLabel;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialValue)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initialValue.length,
        );
  bool _closing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _close([String? value]) {
    if (_closing) return; // evita doble pop (Enter + botón)
    _closing = true;
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _close(_controller.text.trim()),
      ),
      actions: [
        TextButton(onPressed: _close, child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => _close(_controller.text.trim()),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Eliminar',
  bool destructive = true,
}) async {
  final ok = await showSettledDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: AppColors.error)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Hoja inferior con título y lista de acciones.
Future<T?> showActionSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<Widget> Function(BuildContext sheetContext) children,
}) {
  return showSettledSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.headlineSm.copyWith(
                      color: AppColors.onSurface,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: AppTypography.metadata.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: children(sheetContext),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Acción diferida de una hoja de acciones.
typedef SheetTask = Future<void> Function();

/// Hoja de acciones cuyos elementos devuelven un [SheetTask] con
/// `Navigator.pop(sheet, task)`: la tarea se ejecuta cuando la hoja ya
/// terminó de cerrarse, nunca durante su animación de salida.
Future<void> runActionSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<Widget> Function(BuildContext sheetContext) children,
}) async {
  final task = await showActionSheet<SheetTask>(
    context,
    title: title,
    subtitle: subtitle,
    children: children,
  );
  if (task != null && context.mounted) await task();
}

class SheetAction extends StatelessWidget {
  const SheetAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.error : AppColors.onSurface;
    return ListTile(
      onTap: onTap,
      leading: IconBox(
        icon: icon,
        background: destructive
            ? AppColors.errorContainer
            : AppColors.surfaceContainerLow,
        foreground: destructive ? AppColors.error : AppColors.primary,
        size: 36,
        iconSize: 20,
      ),
      title: Text(
        label,
        style: AppTypography.bodyLg.copyWith(
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: trailing,
    );
  }
}

// -----------------------------------------------------------------------------
// Selección de carpeta
// -----------------------------------------------------------------------------

/// Resultado del selector: carpeta elegida o raíz/"Sin clasificar".
sealed class FolderPick {
  const FolderPick();
}

final class PickedRoot extends FolderPick {
  const PickedRoot();
}

final class PickedFolder extends FolderPick {
  const PickedFolder(this.folder);
  final DocumentFolder folder;
}

Future<FolderPick?> showFolderPicker(
  BuildContext context, {
  required String title,
  required String rootLabel,
  String? currentFolderId,
  String? excludeFolderId,
}) {
  return showSettledSheet<FolderPick>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => _FolderPickerSheet(
      title: title,
      rootLabel: rootLabel,
      currentFolderId: currentFolderId,
      excludeFolderId: excludeFolderId,
    ),
  );
}

class _FolderPickerSheet extends ConsumerStatefulWidget {
  const _FolderPickerSheet({
    required this.title,
    required this.rootLabel,
    this.currentFolderId,
    this.excludeFolderId,
  });

  final String title;
  final String rootLabel;
  final String? currentFolderId;
  final String? excludeFolderId;

  @override
  ConsumerState<_FolderPickerSheet> createState() => _FolderPickerSheetState();
}

class _FolderPickerSheetState extends ConsumerState<_FolderPickerSheet> {
  /// Ruta de navegación dentro del árbol (permite elegir subcarpetas).
  final List<DocumentFolder> _path = [];

  @override
  Widget build(BuildContext context) {
    final parent = _path.isEmpty ? null : _path.last;
    final folders = ref.watch(foldersProvider(parent?.id));
    Widget check(bool v) => v
        ? const Icon(Symbols.check_circle, color: AppColors.primary, fill: 1)
        : const SizedBox.shrink();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  if (parent != null)
                    IconButton(
                      tooltip: 'Atrás',
                      onPressed: () => setState(_path.removeLast),
                      icon: const Icon(Symbols.arrow_back),
                    ),
                  Expanded(
                    child: Text(
                      parent?.name ?? widget.title,
                      style: AppTypography.headlineSm.copyWith(
                        color: AppColors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (parent == null)
              SheetAction(
                icon: Symbols.mark_email_unread,
                label: widget.rootLabel,
                trailing: check(widget.currentFolderId == null),
                onTap: () => Navigator.pop(context, const PickedRoot()),
              )
            else
              SheetAction(
                icon: Symbols.drive_file_move,
                label: 'Mover aquí: ${parent.name}',
                trailing: check(widget.currentFolderId == parent.id),
                onTap: () => Navigator.pop(context, PickedFolder(parent)),
              ),
            const Divider(indent: 16, endIndent: 16),
            Flexible(
              child: folders.when(
                loading: () => const LoadingBlock(height: 120),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(errorMessage(e)),
                ),
                data: (list) {
                  final visible = list
                      .where((f) => f.id != widget.excludeFolderId)
                      .toList();
                  if (visible.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No hay carpetas aquí.',
                        style: AppTypography.bodyMd.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return ListView(
                    shrinkWrap: true,
                    children: [
                      for (final f in visible)
                        ListTile(
                          leading: IconBox(
                            icon: FolderStyle.of(f).icon,
                            background: FolderStyle.of(f).boxBg,
                            foreground: FolderStyle.of(f).boxFg,
                            size: 36,
                            iconSize: 20,
                          ),
                          title: Text(f.name),
                          subtitle: Text('${f.documentCount} archivos'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              check(widget.currentFolderId == f.id),
                              IconButton(
                                tooltip: 'Abrir ${f.name}',
                                onPressed: () => setState(() => _path.add(f)),
                                icon: const Icon(Symbols.chevron_right),
                              ),
                            ],
                          ),
                          onTap: () => Navigator.pop(context, PickedFolder(f)),
                        ),
                    ],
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

// -----------------------------------------------------------------------------
// Acciones de documento
// -----------------------------------------------------------------------------

Future<void> openDocument(BuildContext context, DocumentProject document) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => DocumentDetailScreen(documentId: document.id),
    ),
  );
}

Future<void> renameDocument(
  BuildContext context,
  WidgetRef ref,
  DocumentProject d,
) async {
  final title = await showTextInputDialog(
    context,
    title: 'Renombrar documento',
    initialValue: d.title,
    label: 'Título',
  );
  if (title == null || title == d.title || !context.mounted) return;
  final result = await ref.read(documentActionsProvider).rename(d.id, title);
  if (context.mounted) {
    showResult(context, result, success: 'Documento renombrado');
  }
}

Future<void> moveDocument(
  BuildContext context,
  WidgetRef ref,
  DocumentProject d,
) async {
  final pick = await showFolderPicker(
    context,
    title: 'Mover a carpeta',
    rootLabel: 'Sin clasificar',
    currentFolderId: d.folderId,
  );
  if (pick == null || !context.mounted) return;
  final (String? folderId, String name) = switch (pick) {
    PickedRoot() => (null, 'Sin clasificar'),
    PickedFolder(:final folder) => (folder.id, folder.name),
  };
  if (folderId == d.folderId) return;
  final result = await ref.read(documentActionsProvider).move(d.id, folderId);
  if (context.mounted) showResult(context, result, success: 'Movido a "$name"');
}

Future<bool> deleteDocument(
  BuildContext context,
  WidgetRef ref,
  DocumentProject d,
) async {
  final ok = await showConfirmDialog(
    context,
    title: '¿Eliminar documento?',
    message:
        '"${d.title}" y sus ${d.pageCount} página(s) se borrarán del dispositivo. '
        'Esta acción no se puede deshacer.',
  );
  if (!ok || !context.mounted) return false;
  final result = await ref.read(documentActionsProvider).delete(d.id);
  if (!context.mounted) return false;
  return showResult(context, result, success: 'Documento eliminado');
}

/// Importa fotos de la galería como documento nuevo y lo abre. Con
/// [exportPdf] ("Imagen a PDF") ofrece exportarlo a PDF directamente.
Future<void> importGalleryAsDocument(
  BuildContext context,
  WidgetRef ref, {
  bool exportPdf = false,
}) async {
  final result = await ref.read(captureSaverProvider).importGalleryAsDocument();
  if (!context.mounted) return;
  switch (result) {
    case Success(:final value?):
      showAppSnack(context, 'Imágenes importadas como documento', icon: Symbols.image);
      if (exportPdf) {
        try {
          final doc = await ref.read(documentProvider(value).future);
          if (context.mounted) await exportDocument(context, ref, doc);
        } catch (e) {
          if (context.mounted) showAppSnack(context, errorMessage(e), error: true);
        }
        if (!context.mounted) return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => DocumentDetailScreen(documentId: value)),
      );
    case Success():
      break; // selección cancelada
    case Failed(:final failure):
      showAppSnack(context, failure.message, error: true);
  }
}

/// Menú contextual de un documento (Inicio, Archivos, carpeta).
Future<void> showDocumentActionsSheet(
  BuildContext context,
  WidgetRef ref,
  DocumentProject d, {
  bool showOpen = true,
  VoidCallback? onDeleted,
}) {
  // La acción viaja como resultado y se ejecuta con la hoja ya cerrada.
  void after(BuildContext sheet, SheetTask action) => Navigator.pop(sheet, action);

  return runActionSheet(
    context,
    title: d.title,
    subtitle: documentMetadataLine(d),
    children: (sheet) => [
      if (showOpen)
        SheetAction(
          icon: Symbols.open_in_new,
          label: 'Abrir',
          onTap: () => after(sheet, () => openDocument(context, d)),
        ),
      SheetAction(
        icon: Symbols.drive_file_rename_outline,
        label: 'Renombrar',
        onTap: () => after(sheet, () => renameDocument(context, ref, d)),
      ),
      SheetAction(
        icon: Symbols.drive_file_move,
        label: 'Mover a carpeta',
        onTap: () => after(sheet, () => moveDocument(context, ref, d)),
      ),
      SheetAction(
        icon: Symbols.picture_as_pdf,
        label: 'Exportar PDF',
        onTap: () => after(sheet, () => exportDocument(context, ref, d)),
      ),
      SheetAction(
        icon: Symbols.share,
        label: 'Compartir',
        onTap: () => after(
          sheet,
          () => shareDocument(context, ref, d),
        ),
      ),
      SheetAction(
        icon: Symbols.delete,
        label: 'Eliminar',
        destructive: true,
        onTap: () => after(sheet, () async {
          if (await deleteDocument(context, ref, d)) onDeleted?.call();
        }),
      ),
    ],
  );
}

String documentMetadataLine(DocumentProject d) =>
    '${d.pageCount} pág(s) • ${d.kind.label}${d.isUnfiled ? ' • Sin clasificar' : ''}';

// -----------------------------------------------------------------------------
// Acciones de carpeta
// -----------------------------------------------------------------------------

/// Abre [folder]. Si está protegida, pide antes huella o credencial.
Future<void> openFolder(BuildContext context, WidgetRef ref, DocumentFolder folder) async {
  if (folder.isLocked && !await unlockFolder(context, ref, folder, reason: 'Abrir "${folder.name}"')) return;
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => FolderScreen(folderId: folder.id)),
  );
}

/// Autenticación del dispositivo para una carpeta protegida. Muestra el
/// motivo del rechazo y devuelve `true` si se concedió.
Future<bool> unlockFolder(BuildContext context, WidgetRef ref, DocumentFolder folder, {required String reason}) async {
  final outcome = await ref.read(folderLockServiceProvider).authenticate(reason);
  if (!context.mounted) return false;
  switch (outcome) {
    case AuthOutcome.granted:
      return true;
    case AuthOutcome.denied:
      showAppSnack(context, 'Autenticación cancelada', icon: Symbols.lock);
    case AuthOutcome.unavailable:
      showAppSnack(
        context,
        'Configura una huella o un bloqueo de pantalla en el dispositivo para usar carpetas protegidas',
        error: true,
      );
  }
  return false;
}

/// Activa o desactiva la protección de [folder] (siempre con autenticación).
Future<void> toggleFolderLock(BuildContext context, WidgetRef ref, DocumentFolder folder) async {
  final locking = !folder.isLocked;
  final ok = await unlockFolder(
    context,
    ref,
    folder,
    reason: locking ? 'Proteger "${folder.name}"' : 'Quitar la protección de "${folder.name}"',
  );
  if (!ok || !context.mounted) return;
  final r = await ref.read(folderActionsProvider).update(folder.copyWith(isLocked: locking));
  if (context.mounted) {
    showResult(
      context,
      r,
      success: locking ? 'Carpeta protegida: pedirá huella o PIN al abrirla' : 'Protección eliminada',
    );
  }
}

Future<void> createFolder(
  BuildContext context,
  WidgetRef ref, {
  String? parentId,
}) async {
  final name = await showTextInputDialog(
    context,
    title: parentId == null ? 'Nueva carpeta' : 'Nueva subcarpeta',
    confirmLabel: 'Crear',
  );
  if (name == null || name.isEmpty || !context.mounted) return;
  final result = await ref
      .read(folderActionsProvider)
      .create(name: name, parentId: parentId);
  if (context.mounted) {
    showResult(context, result, success: 'Carpeta "$name" creada');
  }
}

Future<bool> deleteFolder(
  BuildContext context,
  WidgetRef ref,
  DocumentFolder f,
) async {
  final choice = await showSettledDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('¿Eliminar "${f.name}"?'),
      content: Text(
        f.documentCount == 0
            ? 'La carpeta y sus subcarpetas se eliminarán.'
            : 'Contiene ${f.documentCount} documento(s). Puedes conservarlos en '
                  '"Sin clasificar" o eliminarlos definitivamente.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (f.documentCount > 0)
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Borrar todo'),
          ),
        FilledButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(
            f.documentCount > 0 ? 'Conservar documentos' : 'Eliminar',
          ),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return false;
  final result = await ref
      .read(folderActionsProvider)
      .delete(f.id, deleteContents: choice);
  if (!context.mounted) return false;
  return showResult(context, result, success: 'Carpeta eliminada');
}

Future<void> showFolderActionsSheet(
  BuildContext context,
  WidgetRef ref,
  DocumentFolder f, {
  VoidCallback? onDeleted,
}) {
  // La acción viaja como resultado y se ejecuta con la hoja ya cerrada.
  void after(BuildContext sheet, SheetTask action) => Navigator.pop(sheet, action);

  return runActionSheet(
    context,
    title: f.name,
    subtitle: '${f.documentCount} archivos',
    children: (sheet) => [
      SheetAction(
        icon: Symbols.folder_open,
        label: 'Abrir',
        onTap: () => after(sheet, () => openFolder(context, ref, f)),
      ),
      SheetAction(
        icon: f.isLocked ? Symbols.lock_open : Symbols.fingerprint,
        label: f.isLocked ? 'Quitar protección' : 'Proteger con huella / PIN',
        onTap: () => after(sheet, () => toggleFolderLock(context, ref, f)),
      ),
      SheetAction(
        icon: Symbols.drive_file_rename_outline,
        label: 'Renombrar',
        onTap: () => after(sheet, () async {
          final name = await showTextInputDialog(
            context,
            title: 'Renombrar carpeta',
            initialValue: f.name,
          );
          if (name == null ||
              name.isEmpty ||
              name == f.name ||
              !context.mounted) {
            return;
          }
          final r = await ref
              .read(folderActionsProvider)
              .update(f.copyWith(name: name));
          if (context.mounted) {
            showResult(context, r, success: 'Carpeta renombrada');
          }
        }),
      ),
      SheetAction(
        icon: Symbols.drive_file_move,
        label: 'Mover a…',
        onTap: () => after(sheet, () async {
          final pick = await showFolderPicker(
            context,
            title: 'Mover carpeta',
            rootLabel: 'Nivel principal',
            currentFolderId: f.parentId,
            excludeFolderId: f.id,
          );
          if (pick == null || !context.mounted) return;
          final updated = switch (pick) {
            PickedRoot() => f.copyWith(clearParent: true),
            PickedFolder(:final folder) => f.copyWith(parentId: folder.id),
          };
          final r = await ref.read(folderActionsProvider).update(updated);
          if (context.mounted) {
            showResult(context, r, success: 'Carpeta movida');
          }
        }),
      ),
      SheetAction(
        icon: Symbols.delete,
        label: 'Eliminar',
        destructive: true,
        onTap: () => after(sheet, () async {
          if (f.isLocked && !await unlockFolder(context, ref, f, reason: 'Eliminar "${f.name}"')) return;
          if (!context.mounted) return;
          if (await deleteFolder(context, ref, f)) onDeleted?.call();
        }),
      ),
    ],
  );
}
