import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';
import '../../data/datasources/file_storage_service.dart';
import '../../domain/domain.dart';
import 'core_providers.dart';
import 'folder_providers.dart';
import 'result_extensions.dart';

/// Filtro para listas de documentos (los records tienen igualdad por valor,
/// así que sirven como argumento de `family`).
typedef DocumentQuery = ({
  String? folderId,
  bool onlyUnfiled,
  DocumentSort sort,
});

const DocumentQuery allDocumentsQuery = (
  folderId: null,
  onlyUnfiled: false,
  sort: DocumentSort.updatedDesc,
);

/// Inicio → "Archivos recientes".
final recentDocumentsProvider = FutureProvider<List<DocumentProject>>((
  ref,
) async {
  await ref.watch(appStartupProvider.future);
  final repo = ref.watch(documentRepositoryProvider);
  return (await repo.getRecentDocuments(
    limit: AppConstants.recentDocumentsLimit,
  )).unwrap();
});

/// Archivos → lista filtrada por carpeta / sin clasificar / orden.
final documentsProvider =
    FutureProvider.family<List<DocumentProject>, DocumentQuery>((ref, q) async {
      await ref.watch(appStartupProvider.future);
      final repo = ref.watch(documentRepositoryProvider);
      return (await repo.getDocuments(
        folderId: q.folderId,
        onlyUnfiled: q.onlyUnfiled,
        sort: q.sort,
      )).unwrap();
    });

final documentProvider = FutureProvider.family<DocumentProject, String>((
  ref,
  id,
) async {
  await ref.watch(appStartupProvider.future);
  return (await ref.watch(documentRepositoryProvider).getDocumentById(id))
      .unwrap();
});

/// Búsqueda por título y texto OCR.
final documentSearchProvider =
    FutureProvider.family<List<DocumentProject>, String>((ref, query) async {
      await ref.watch(appStartupProvider.future);
      return (await ref
              .watch(documentRepositoryProvider)
              .searchDocuments(query))
          .unwrap();
    });

/// Mutaciones de documentos. Cada operación invalida las consultas afectadas
/// y devuelve el [Result] para que la UI muestre errores puntuales.
final documentActionsProvider = Provider<DocumentActions>(DocumentActions.new);

class DocumentActions {
  DocumentActions(this._ref);

  final Ref _ref;

  DocumentRepository get _repo => _ref.read(documentRepositoryProvider);

  Future<Result<DocumentProject>> save(DocumentProject document) =>
      _run(() => _repo.saveDocument(document));

  Future<Result<DocumentProject>> rename(String id, String title) =>
      _run(() => _repo.renameDocument(id, title));

  Future<Result<DocumentProject>> move(String id, String? folderId) =>
      _run(() => _repo.moveDocument(id, folderId));

  Future<Result<void>> delete(String id) =>
      _run(() => _repo.deleteDocument(id));

  Future<Result<ScannedPage>> addPage(String documentId, ScannedPage page) =>
      _run(() => _repo.addPage(documentId, page));

  Future<Result<ScannedPage>> updatePage(ScannedPage page) =>
      _run(() => _repo.updatePage(page));

  Future<Result<void>> deletePage(String pageId) =>
      _run(() => _repo.deletePage(pageId));

  Future<Result<List<ScannedPage>>> reorderPages(
    String documentId,
    List<String> orderedPageIds,
  ) => _run(() => _repo.reorderPages(documentId, orderedPageIds));

  /// Siembra datos de ejemplo bajo demanda (p. ej. desde un menú de depuración).
  Future<bool> seedDemoData() async {
    final seeded = await _ref.read(seedDataServiceProvider).seedIfEmpty();
    if (seeded) invalidateDocumentQueries(_ref);
    return seeded;
  }

  /// Ajustes → "Limpiar caché": borra archivos que ninguna página referencia.
  Future<Result<OrphanCleanupResult>> cleanOrphanFiles() async {
    final docs = await _repo.getDocuments();
    if (docs case Failed(:final failure)) return Failed(failure);
    final all = docs.valueOrNull!;
    try {
      final result = await _ref
          .read(fileStorageServiceProvider)
          .deleteOrphans(
            validDocumentIds: {for (final d in all) d.id},
            referencedPaths: {
              for (final d in all)
                for (final p in d.pages) ...p.filePaths,
              for (final d in all) ?d.pdfPath,
            },
          );
      return Success(result);
    } catch (e) {
      return Failed(StorageFailure('No se pudo limpiar la caché: $e'));
    }
  }

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    final result = await action();
    if (result.isSuccess) invalidateDocumentQueries(_ref);
    return result;
  }
}

/// Refresca todas las consultas que dependen de documentos o carpetas.
void invalidateDocumentQueries(Ref ref) {
  ref
    ..invalidate(recentDocumentsProvider)
    ..invalidate(documentsProvider)
    ..invalidate(documentProvider)
    ..invalidate(documentSearchProvider)
    ..invalidate(foldersProvider)
    ..invalidate(folderProvider);
}

/// Variante de [invalidateDocumentQueries] para widgets (pull-to-refresh).
void refreshDocumentQueries(WidgetRef ref) {
  ref
    ..invalidate(recentDocumentsProvider)
    ..invalidate(documentsProvider)
    ..invalidate(documentProvider)
    ..invalidate(documentSearchProvider)
    ..invalidate(foldersProvider)
    ..invalidate(folderProvider);
}
