import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/exceptions.dart';
import '../../core/errors/result.dart';
import '../../domain/domain.dart';
import '../datasources/file_storage_service.dart';
import '../datasources/local_database_service.dart';
import '../models/db_mappers.dart';
import 'repository_guard.dart';

/// Implementación SQLite + disco de [DocumentRepository].
///
/// Invariantes que mantiene en cada mutación de páginas:
/// - `page_order` es contiguo (0..n-1) dentro de cada documento.
/// - `pages.file_size_bytes` = tamaño real en disco de los archivos de la página.
/// - `documents.page_count` / `total_size_bytes` se recalculan desde `pages`.
/// - `documents.updated_at` se actualiza.
class DocumentRepositoryImpl implements DocumentRepository {
  DocumentRepositoryImpl({
    required LocalDatabaseService database,
    required FileStorageService storage,
    DateTime Function()? clock,
  })  : _db = database,
        _storage = storage,
        _clock = clock ?? DateTime.now;

  final LocalDatabaseService _db;
  final FileStorageService _storage;
  final DateTime Function() _clock;

  static const _docs = AppConstants.tableDocuments;
  static const _pages = AppConstants.tablePages;
  static const _folders = AppConstants.tableFolders;

  // ---------------------------------------------------------------------------
  // Consultas
  // ---------------------------------------------------------------------------

  /// Ids de carpetas protegidas y de todas sus subcarpetas.
  static const String _lockedFolderIds = '''(
    WITH RECURSIVE locked(id) AS (
      SELECT ${DbCols.id} FROM ${AppConstants.tableFolders} WHERE ${DbCols.isLocked} = 1
      UNION
      SELECT f.${DbCols.id} FROM ${AppConstants.tableFolders} f JOIN locked l ON f.${DbCols.parentId} = l.id
    )
    SELECT id FROM locked)''';

  static const String _notLocked =
      '(${DbCols.folderId} IS NULL OR ${DbCols.folderId} NOT IN $_lockedFolderIds)';

  @override
  AsyncResult<List<DocumentProject>> getDocuments({
    String? folderId,
    bool onlyUnfiled = false,
    DocumentSort sort = DocumentSort.updatedDesc,
  }) {
    return guardResult(() async {
      final db = await _db.database;
      final String? where;
      final List<Object?>? args;
      if (onlyUnfiled) {
        where = '${DbCols.folderId} IS NULL';
        args = null;
      } else if (folderId != null) {
        where = '${DbCols.folderId} = ?';
        args = [folderId];
      } else {
        // Vista general: sin el contenido de carpetas protegidas.
        where = _notLocked;
        args = null;
      }
      final rows = await db.query(
        _docs,
        where: where,
        whereArgs: args,
        orderBy: _orderBy(sort),
      );
      return _withPages(db, rows);
    });
  }

  @override
  AsyncResult<List<DocumentProject>> getRecentDocuments({
    int limit = AppConstants.recentDocumentsLimit,
  }) {
    return guardResult(() async {
      final db = await _db.database;
      final rows = await db.query(
        _docs,
        where: _notLocked,
        orderBy: '${DbCols.updatedAt} DESC',
        limit: limit,
      );
      return _withPages(db, rows);
    });
  }

  @override
  AsyncResult<List<DocumentProject>> searchDocuments(String query) {
    return guardResult(() async {
      final term = query.trim();
      if (term.isEmpty) return const <DocumentProject>[];
      final db = await _db.database;
      final like = '%${_escapeLike(term)}%';
      final rows = await db.rawQuery(
        '''
        SELECT d.* FROM $_docs d
        WHERE (d.${DbCols.folderId} IS NULL OR d.${DbCols.folderId} NOT IN $_lockedFolderIds)
          AND (d.${DbCols.title} LIKE ? ESCAPE '\\'
           OR EXISTS (
             SELECT 1 FROM $_pages p
             WHERE p.${DbCols.documentId} = d.${DbCols.id}
               AND p.${DbCols.ocrText} IS NOT NULL
               AND p.${DbCols.ocrText} LIKE ? ESCAPE '\\'
           ))
        ORDER BY d.${DbCols.updatedAt} DESC
        ''',
        [like, like],
      );
      return _withPages(db, rows);
    });
  }

  @override
  AsyncResult<DocumentProject> getDocumentById(String id) {
    return guardResult(() async => _loadDocument(await _db.database, id));
  }

  // ---------------------------------------------------------------------------
  // Mutaciones de documento
  // ---------------------------------------------------------------------------

  @override
  AsyncResult<DocumentProject> saveDocument(DocumentProject document) {
    return guardResult(() async {
      final title = _validTitle(document.title);
      final db = await _db.database;

      // Tamaños reales en disco, calculados fuera de la transacción.
      final sizedPages = <ScannedPage>[
        for (final (i, page) in document.pages.indexed)
          page.copyWith(
            documentId: document.id,
            order: i,
            fileSizeBytes: await _pageDiskSize(page),
          ),
      ];

      final removedPages = <ScannedPage>[];
      await db.transaction((txn) async {
        await _ensureFolderExists(txn, document.folderId);

        final row = DbMappers.documentToRow(
          document.copyWith(title: title, updatedAt: _clock()),
        );
        final updated = await txn.update(
          _docs,
          row,
          where: '${DbCols.id} = ?',
          whereArgs: [document.id],
        );
        if (updated == 0) await txn.insert(_docs, row);

        final keepIds = {for (final pg in sizedPages) pg.id};
        final existing = await _pagesOf(txn, document.id);
        for (final old in existing.where((pg) => !keepIds.contains(pg.id))) {
          removedPages.add(old);
          await txn.delete(_pages, where: '${DbCols.id} = ?', whereArgs: [old.id]);
        }
        final existingIds = {for (final pg in existing) pg.id};
        for (final pg in sizedPages) {
          final pageRow = DbMappers.pageToRow(pg);
          if (existingIds.contains(pg.id)) {
            await txn.update(
              _pages,
              pageRow,
              where: '${DbCols.id} = ?',
              whereArgs: [pg.id],
            );
          } else {
            await txn.insert(_pages, pageRow);
          }
        }
        await _recalculate(txn, document.id);
      });

      await _deletePageFiles(removedPages, keep: sizedPages);
      return _loadDocument(db, document.id);
    });
  }

  @override
  AsyncResult<DocumentProject> renameDocument(String id, String newTitle) {
    return guardResult(() async {
      final title = _validTitle(newTitle);
      final db = await _db.database;
      await _updateDocumentColumns(db, id, {DbCols.title: title});
      return _loadDocument(db, id);
    });
  }

  @override
  AsyncResult<DocumentProject> moveDocument(String id, String? folderId) {
    return guardResult(() async {
      final db = await _db.database;
      await db.transaction((txn) async {
        await _ensureFolderExists(txn, folderId);
        await _updateDocumentColumns(txn, id, {DbCols.folderId: folderId});
      });
      return _loadDocument(db, id);
    });
  }

  @override
  AsyncResult<void> deleteDocument(String id) {
    return guardResult(() async {
      final db = await _db.database;
      // ON DELETE CASCADE elimina sus páginas.
      final deleted = await db.delete(
        _docs,
        where: '${DbCols.id} = ?',
        whereArgs: [id],
      );
      if (deleted == 0) throw NotFoundException('Documento $id no encontrado');
      await _storage.deleteDocumentDirectory(id);
    });
  }

  // ---------------------------------------------------------------------------
  // Mutaciones de páginas
  // ---------------------------------------------------------------------------

  @override
  AsyncResult<ScannedPage> addPage(String documentId, ScannedPage page) {
    return guardResult(() async {
      final db = await _db.database;
      final size = await _pageDiskSize(page);
      late ScannedPage stored;

      await db.transaction((txn) async {
        await _ensureDocumentExists(txn, documentId);
        final count = await _pageCount(txn, documentId);
        final position = page.order.clamp(0, count);

        // Hace hueco desplazando las páginas posteriores.
        await txn.rawUpdate(
          'UPDATE $_pages SET ${DbCols.pageOrder} = ${DbCols.pageOrder} + 1 '
          'WHERE ${DbCols.documentId} = ? AND ${DbCols.pageOrder} >= ?',
          [documentId, position],
        );
        stored = page.copyWith(
          documentId: documentId,
          order: position,
          fileSizeBytes: size,
        );
        await txn.insert(_pages, DbMappers.pageToRow(stored));
        await _recalculate(txn, documentId);
      });
      return stored;
    });
  }

  @override
  AsyncResult<ScannedPage> updatePage(ScannedPage page) {
    return guardResult(() async {
      final db = await _db.database;
      final size = await _pageDiskSize(page);
      ScannedPage? previous;
      late ScannedPage stored;

      await db.transaction((txn) async {
        previous = await _loadPage(txn, page.id);
        // El documento y la posición solo cambian vía addPage / reorderPages.
        stored = page.copyWith(
          documentId: previous!.documentId,
          order: previous!.order,
          fileSizeBytes: size,
        );
        await txn.update(
          _pages,
          DbMappers.pageToRow(stored),
          where: '${DbCols.id} = ?',
          whereArgs: [page.id],
        );
        await _recalculate(txn, stored.documentId);
      });

      // Borra los archivos reemplazados (p. ej. nueva imagen procesada).
      await _deletePageFiles([previous!], keep: [stored]);
      return stored;
    });
  }

  @override
  AsyncResult<void> deletePage(String pageId) {
    return guardResult(() async {
      final db = await _db.database;
      late ScannedPage removed;
      await db.transaction((txn) async {
        removed = await _loadPage(txn, pageId);
        await txn.delete(_pages, where: '${DbCols.id} = ?', whereArgs: [pageId]);
        await _normalizeOrder(txn, removed.documentId);
        await _recalculate(txn, removed.documentId);
      });
      await _deletePageFiles([removed]);
    });
  }

  @override
  AsyncResult<List<ScannedPage>> reorderPages(
    String documentId,
    List<String> orderedPageIds,
  ) {
    return guardResult(() async {
      final db = await _db.database;
      await db.transaction((txn) async {
        await _ensureDocumentExists(txn, documentId);
        final current = await _pagesOf(txn, documentId);
        final currentIds = {for (final pg in current) pg.id};
        final requested = orderedPageIds.toSet();
        if (requested.length != orderedPageIds.length ||
            requested.length != currentIds.length ||
            !requested.containsAll(currentIds)) {
          throw const ValidationException(
            'El nuevo orden debe contener exactamente las páginas del documento.',
          );
        }
        for (final (i, id) in orderedPageIds.indexed) {
          await txn.update(
            _pages,
            {DbCols.pageOrder: i},
            where: '${DbCols.id} = ?',
            whereArgs: [id],
          );
        }
        await _recalculate(txn, documentId);
      });
      return _pagesOf(db, documentId);
    });
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Recalcula conteo de páginas, tamaño total y fecha de modificación.
  Future<void> _recalculate(DatabaseExecutor db, String documentId) async {
    await db.rawUpdate(
      '''
      UPDATE $_docs SET
        ${DbCols.pageCount} = (
          SELECT COUNT(*) FROM $_pages WHERE ${DbCols.documentId} = ?1),
        ${DbCols.totalSizeBytes} = (
          SELECT COALESCE(SUM(${DbCols.fileSizeBytes}), 0)
          FROM $_pages WHERE ${DbCols.documentId} = ?1),
        ${DbCols.updatedAt} = ?2
      WHERE ${DbCols.id} = ?1
      ''',
      [documentId, _clock().millisecondsSinceEpoch],
    );
  }

  /// Reasigna `page_order` como 0..n-1 respetando el orden actual.
  Future<void> _normalizeOrder(DatabaseExecutor db, String documentId) async {
    final pages = await _pagesOf(db, documentId);
    for (final (i, pg) in pages.indexed) {
      if (pg.order != i) {
        await db.update(
          _pages,
          {DbCols.pageOrder: i},
          where: '${DbCols.id} = ?',
          whereArgs: [pg.id],
        );
      }
    }
  }

  Future<void> _updateDocumentColumns(
    DatabaseExecutor db,
    String id,
    Map<String, Object?> values,
  ) async {
    final count = await db.update(
      _docs,
      {...values, DbCols.updatedAt: _clock().millisecondsSinceEpoch},
      where: '${DbCols.id} = ?',
      whereArgs: [id],
    );
    if (count == 0) throw NotFoundException('Documento $id no encontrado');
  }

  Future<DocumentProject> _loadDocument(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      _docs,
      where: '${DbCols.id} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw NotFoundException('Documento $id no encontrado');
    return DbMappers.documentFromRow(rows.first, await _pagesOf(db, id));
  }

  /// Carga las páginas de varios documentos con una sola consulta.
  Future<List<DocumentProject>> _withPages(
    DatabaseExecutor db,
    List<Map<String, Object?>> rows,
  ) async {
    if (rows.isEmpty) return const [];
    final ids = [for (final r in rows) r[DbCols.id]! as String];
    final pageRows = await db.query(
      _pages,
      where: '${DbCols.documentId} IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
      orderBy: '${DbCols.documentId}, ${DbCols.pageOrder}',
    );
    final byDoc = <String, List<ScannedPage>>{};
    for (final r in pageRows) {
      final page = DbMappers.pageFromRow(r);
      (byDoc[page.documentId] ??= []).add(page);
    }
    return [
      for (final r in rows)
        DbMappers.documentFromRow(r, byDoc[r[DbCols.id]] ?? const []),
    ];
  }

  Future<List<ScannedPage>> _pagesOf(DatabaseExecutor db, String documentId) async {
    final rows = await db.query(
      _pages,
      where: '${DbCols.documentId} = ?',
      whereArgs: [documentId],
      orderBy: DbCols.pageOrder,
    );
    return rows.map(DbMappers.pageFromRow).toList();
  }

  Future<ScannedPage> _loadPage(DatabaseExecutor db, String pageId) async {
    final rows = await db.query(
      _pages,
      where: '${DbCols.id} = ?',
      whereArgs: [pageId],
      limit: 1,
    );
    if (rows.isEmpty) throw NotFoundException('Página $pageId no encontrada');
    return DbMappers.pageFromRow(rows.first);
  }

  Future<int> _pageCount(DatabaseExecutor db, String documentId) async {
    return Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM $_pages WHERE ${DbCols.documentId} = ?',
            [documentId],
          ),
        ) ??
        0;
  }

  Future<void> _ensureDocumentExists(DatabaseExecutor db, String id) async {
    final rows = await db.query(
      _docs,
      columns: [DbCols.id],
      where: '${DbCols.id} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw NotFoundException('Documento $id no encontrado');
  }

  Future<void> _ensureFolderExists(DatabaseExecutor db, String? folderId) async {
    if (folderId == null) return;
    final rows = await db.query(
      _folders,
      columns: [DbCols.id],
      where: '${DbCols.id} = ?',
      whereArgs: [folderId],
      limit: 1,
    );
    if (rows.isEmpty) throw NotFoundException('Carpeta $folderId no encontrada');
  }

  Future<int> _pageDiskSize(ScannedPage page) =>
      _storage.filesSize(page.filePaths);

  /// Borra los archivos de [pages] que no sigan referenciados por [keep].
  Future<void> _deletePageFiles(
    Iterable<ScannedPage> pages, {
    Iterable<ScannedPage> keep = const [],
  }) async {
    final kept = {for (final pg in keep) ...pg.filePaths};
    await _storage.deleteFiles([
      for (final pg in pages)
        for (final path in pg.filePaths)
          if (!kept.contains(path)) path,
    ]);
  }

  String _validTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El título no puede estar vacío.');
    }
    return trimmed;
  }

  static String _escapeLike(String s) => s
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  static String _orderBy(DocumentSort sort) => switch (sort) {
        DocumentSort.updatedDesc => '${DbCols.updatedAt} DESC',
        DocumentSort.updatedAsc => '${DbCols.updatedAt} ASC',
        DocumentSort.nameAsc => '${DbCols.title} COLLATE NOCASE ASC',
        DocumentSort.nameDesc => '${DbCols.title} COLLATE NOCASE DESC',
        DocumentSort.sizeDesc => '${DbCols.totalSizeBytes} DESC',
      };
}
