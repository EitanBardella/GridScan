import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../providers/folder_providers.dart';
import '../widgets/common.dart';
import '../widgets/dialogs.dart';
import '../widgets/feedback.dart';
import '../widgets/folder_card.dart';
import 'files_screen.dart';

/// Contenido de una carpeta: subcarpetas y documentos.
class FolderScreen extends ConsumerWidget {
  const FolderScreen({super.key, required this.folderId});

  final String folderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folder = ref.watch(folderProvider(folderId));
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: folder.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const Text('Carpeta'),
          data: (f) {
            final s = FolderStyle.of(f);
            return Row(
              children: [
                IconBox(
                  icon: s.icon,
                  background: s.boxBg,
                  foreground: s.boxFg,
                  size: 36,
                  iconSize: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${f.documentCount} archivos • ${Formatters.fileSize(f.totalSizeBytes)}',
                        style: AppTypography.metadata.copyWith(
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          if (folder.value case final f?)
            IconButton(
              tooltip: 'Opciones de carpeta',
              icon: const Icon(Symbols.more_vert),
              onPressed: () => showFolderActionsSheet(
                context,
                ref,
                f,
                onDeleted: () {
                  if (context.mounted) Navigator.of(context).maybePop();
                },
              ),
            ),
        ],
      ),
      body: folder.hasError
          ? Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: ErrorBlock(message: errorMessage(folder.error!)),
            )
          : FolderExplorer(folderId: folderId),
    );
  }
}
