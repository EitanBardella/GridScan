import '../../core/errors/result.dart';
import '../entities/document_folder.dart';

/// Contrato de persistencia de carpetas.
abstract interface class FolderRepository {
  /// Carpetas hijas de [parentId] (raíz si es `null`), con estadísticas.
  AsyncResult<List<DocumentFolder>> getFolders({String? parentId});

  AsyncResult<DocumentFolder> getFolderById(String id);

  AsyncResult<DocumentFolder> createFolder({
    required String name,
    String? parentId,
    FolderIcon icon = FolderIcon.folder,
    int? colorValue,
  });

  AsyncResult<DocumentFolder> updateFolder(DocumentFolder folder);

  /// Elimina la carpeta. Si [deleteContents] es `false`, sus documentos
  /// pasan a "Sin clasificar".
  AsyncResult<void> deleteFolder(String id, {bool deleteContents = false});
}
