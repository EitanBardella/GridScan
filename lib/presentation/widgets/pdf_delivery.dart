import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../providers/scan_session_provider.dart';
import 'dialogs.dart';
import 'feedback.dart';

/// Comparte un archivo con la hoja nativa del sistema.
Future<void> shareFile(
  BuildContext context,
  WidgetRef ref, {
  required Uint8List bytes,
  required String fileName,
  String mimeType = 'application/pdf',
}) async {
  final box = context.findRenderObject() as RenderBox?;
  try {
    final path = await ref.read(processingServiceProvider).writeShareFile(fileName, bytes);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: mimeType, name: fileName)],
        title: fileName,
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'No se pudo compartir: ${errorMessage(e)}', error: true);
  }
}

/// Comparte varios archivos ya escritos en disco.
Future<void> shareFiles(BuildContext context, List<String> paths, {required String mimeType}) async {
  final box = context.findRenderObject() as RenderBox?;
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [for (final path in paths) XFile(path, mimeType: mimeType)],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'No se pudo compartir: ${errorMessage(e)}', error: true);
  }
}

/// Guarda en una ubicación elegida por el usuario (Descargas por defecto en
/// el selector del sistema).
Future<void> saveFileToDevice(
  BuildContext context, {
  required Uint8List bytes,
  required String fileName,
  String mimeType = 'application/pdf',
}) async {
  try {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      dialogTitle: 'Guardar $fileName',
    );
    if (uri != null && context.mounted) {
      showAppSnack(context, '"$fileName" guardado', icon: Symbols.download_done);
    }
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'No se pudo guardar: ${errorMessage(e)}', error: true);
  }
}

/// Vista previa nativa con opción de imprimir.
Future<void> previewAndPrint(BuildContext context, {required Uint8List bytes, required String fileName}) async {
  try {
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: fileName);
  } catch (e) {
    if (context.mounted) showAppSnack(context, 'Vista previa no disponible: ${errorMessage(e)}', error: true);
  }
}

/// Hoja de resultado de cualquier operación que produce un PDF.
Future<void> showPdfResultSheet(
  BuildContext context,
  WidgetRef ref, {
  required Uint8List bytes,
  required String fileName,
  required String title,
  String? detail,
  bool protected = false,
}) {
  // La acción viaja como resultado y se ejecuta con la hoja ya cerrada.
  void after(BuildContext sheet, SheetTask action) => Navigator.pop(sheet, action);

  final meta = [
    Formatters.fileSize(bytes.length),
    if (protected) 'Protegido',
    ?detail,
  ].join(Formatters.separator);

  return runActionSheet(
    context,
    title: title,
    subtitle: '$fileName${Formatters.separator}$meta',
    children: (sheet) => [
      SheetAction(
        icon: Symbols.share,
        label: 'Compartir',
        onTap: () => after(sheet, () => shareFile(context, ref, bytes: bytes, fileName: fileName)),
      ),
      SheetAction(
        icon: Symbols.download,
        label: 'Guardar en Descargas',
        onTap: () => after(sheet, () => saveFileToDevice(context, bytes: bytes, fileName: fileName)),
      ),
      if (!protected)
        SheetAction(
          icon: Symbols.print,
          label: 'Vista previa e imprimir',
          onTap: () => after(sheet, () => previewAndPrint(context, bytes: bytes, fileName: fileName)),
        ),
    ],
  );
}

/// Etiqueta "Ahorro: 2.1 MB (64 %)".
String savingsLabel(int before, int after) {
  final saved = before - after;
  if (saved <= 0) return 'Ya estaba optimizado';
  final pct = (saved * 100 / before).round();
  return '${Formatters.fileSize(before)} → ${Formatters.fileSize(after)} (−$pct %)';
}

/// Color de acento para resultados positivos.
const Color savingsColor = AppColors.secondary;
