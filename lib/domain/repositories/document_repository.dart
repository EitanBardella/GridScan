import '../../core/errors/result.dart';
import '../entities/document_project.dart';
import '../entities/scanned_page.dart';

/// Ordenación de listas de documentos (pantalla Archivos → "Tamaño ▾").
enum DocumentSort { updatedDesc, updatedAsc, nameAsc, nameDesc, sizeDesc }

/// Contrato de persistencia de documentos y sus páginas.
abstract interface class DocumentRepository {
  /// Documentos, opcionalmente filtrados por carpeta.
  /// `onlyUnfiled: true` devuelve solo los que no tienen carpeta.
  AsyncResult<List<DocumentProject>> getDocuments({
    String? folderId,
    bool onlyUnfiled = false,
    DocumentSort sort = DocumentSort.updatedDesc,
  });

  /// Últimos documentos modificados (pantalla Inicio → "Archivos recientes").
  AsyncResult<List<DocumentProject>> getRecentDocuments({int limit = 10});

  AsyncResult<List<DocumentProject>> searchDocuments(String query);

  AsyncResult<DocumentProject> getDocumentById(String id);

  /// Crea o actualiza el documento junto con sus páginas.
  AsyncResult<DocumentProject> saveDocument(DocumentProject document);

  AsyncResult<DocumentProject> renameDocument(String id, String newTitle);

  /// Mueve a una carpeta; `folderId == null` lo deja sin clasificar.
  AsyncResult<DocumentProject> moveDocument(String id, String? folderId);

  /// Elimina el documento, sus páginas y sus archivos en disco.
  AsyncResult<void> deleteDocument(String id);

  // --- Páginas --------------------------------------------------------------

  AsyncResult<ScannedPage> addPage(String documentId, ScannedPage page);

  AsyncResult<ScannedPage> updatePage(ScannedPage page);

  AsyncResult<void> deletePage(String pageId);

  /// Reordena según la lista de ids proporcionada.
  AsyncResult<List<ScannedPage>> reorderPages(
    String documentId,
    List<String> orderedPageIds,
  );
}
