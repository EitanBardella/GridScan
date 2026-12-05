import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/result.dart';
import '../../domain/domain.dart';
import 'core_providers.dart';
import 'document_providers.dart';
import 'result_extensions.dart';

/// Carpetas hijas de un padre (`null` = raíz), con estadísticas.
final foldersProvider = FutureProvider.family<List<DocumentFolder>, String?>((
  ref,
  parentId,
) async {
  await ref.watch(appStartupProvider.future);
  return (await ref
          .watch(folderRepositoryProvider)
          .getFolders(parentId: parentId))
      .unwrap();
});

final folderProvider = FutureProvider.family<DocumentFolder, String>((
  ref,
  id,
) async {
  await ref.watch(appStartupProvider.future);
  return (await ref.watch(folderRepositoryProvider).getFolderById(id)).unwrap();
});

final folderActionsProvider = Provider<FolderActions>(FolderActions.new);

class FolderActions {
  FolderActions(this._ref);

  final Ref _ref;

  FolderRepository get _repo => _ref.read(folderRepositoryProvider);

  Future<Result<DocumentFolder>> create({
    required String name,
    String? parentId,
    FolderIcon icon = FolderIcon.folder,
    int? colorValue,
  }) => _run(
    () => _repo.createFolder(
      name: name,
      parentId: parentId,
      icon: icon,
      colorValue: colorValue,
    ),
  );

  Future<Result<DocumentFolder>> update(DocumentFolder folder) =>
      _run(() => _repo.updateFolder(folder));

  Future<Result<void>> delete(String id, {bool deleteContents = false}) =>
      _run(() => _repo.deleteFolder(id, deleteContents: deleteContents));

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    final result = await action();
    // Borrar/mover carpetas también cambia listas de documentos.
    if (result.isSuccess) invalidateDocumentQueries(_ref);
    return result;
  }
}
