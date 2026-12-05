import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/utils/formatters.dart';
import '../providers/core_providers.dart';
import '../providers/document_providers.dart';
import 'dialogs.dart';
import 'feedback.dart';
import 'pdf_delivery.dart';

const _zipMime = 'application/zip';

/// Ajustes → "Exportar respaldo (.zip)": crea el respaldo y ofrece
/// compartirlo o guardarlo en el dispositivo.
Future<void> exportBackup(BuildContext context, WidgetRef ref) async {
  final summary = await runTask(
    context,
    'Creando respaldo…',
    () => ref.read(backupServiceProvider).export(),
  );
  if (summary == null || !context.mounted) return;
  final fileName = p.basename(summary.path);
  await runActionSheet(
    context,
    title: 'Respaldo listo',
    subtitle: '$fileName${Formatters.separator}${Formatters.fileSize(summary.sizeBytes)}'
        '${Formatters.separator}${summary.files} archivos',
    children: (sheet) => [
      SheetAction(
        icon: Symbols.share,
        label: 'Compartir',
        onTap: () => Navigator.pop<SheetTask>(sheet, () => shareFiles(context, [summary.path], mimeType: _zipMime)),
      ),
      SheetAction(
        icon: Symbols.download,
        label: 'Guardar en el dispositivo',
        onTap: () => Navigator.pop<SheetTask>(sheet, () async {
          final bytes = await File(summary.path).readAsBytes();
          if (context.mounted) {
            await saveFileToDevice(context, bytes: bytes, fileName: fileName, mimeType: _zipMime);
          }
        }),
      ),
    ],
  );
}

/// Ajustes → "Restaurar respaldo (.zip)": elige el archivo, confirma y
/// sustituye la biblioteca.
Future<void> restoreBackup(BuildContext context, WidgetRef ref) async {
  final PlatformFile? file;
  try {
    file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['zip']);
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'No se pudo abrir el selector: ${errorMessage(e)}', error: true);
    return;
  }
  if (file == null || !context.mounted) return;
  final ok = await showConfirmDialog(
    context,
    title: '¿Restaurar respaldo?',
    message: 'Los documentos, carpetas y firmas actuales se sustituirán por los de "${file.name}". '
        'Esta acción no se puede deshacer.',
    confirmLabel: 'Restaurar',
  );
  if (!ok || !context.mounted) return;

  final picked = file;
  final summary = await runTask(context, 'Restaurando respaldo…', () async {
    final path = picked.path ??
        await ref.read(fileStorageServiceProvider).writeTempFile(picked.name, await picked.readAsBytes());
    return ref.read(backupServiceProvider).restore(path);
  });
  if (summary == null || !context.mounted) return;
  // Mismos nombres de archivo con contenido distinto: vaciar la caché de imágenes.
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  refreshDocumentQueries(ref);
  final date = summary.createdAt;
  showAppSnack(
    context,
    date == null ? 'Respaldo restaurado' : 'Respaldo del ${date.day}/${date.month}/${date.year} restaurado',
    icon: Symbols.settings_backup_restore,
  );
}
