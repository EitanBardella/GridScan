import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/exceptions.dart';
import '../../core/errors/result.dart';
import '../../core/utils/id_generator.dart';
import '../../domain/domain.dart';
import '../datasources/file_storage_service.dart';
import '../datasources/local_database_service.dart';
import '../models/db_mappers.dart';
import 'repository_guard.dart';

/// Implementación SQLite de [FolderRepository].
class FolderRepositoryImpl implements FolderRepository {
  FolderRepositoryImpl({
    required LocalDatabaseService database,
    required FileStorageService storage,
    DateTime Function()? clock,
  })  : _db = database,
        _storage = storage,
        _clock = clock ?? DateTime.now;

  final LocalDatabaseService _db;
  final FileStorageService _storage;
  final DateTime Function() _clock;

  static const _folders = AppConstants.tableFolders;
  static const _docs = AppConstants.tableDocuments;

  /// Carpetas con estadísticas agregadas (documentos directos).
  static const _selectWithStats = '''
    SELECT f.*,
      (SELECT COUNT(*) FROM $_docs d
        WHERE d.${DbCols.folderId} = f.${DbCols.id}) AS ${DbCols.documentCount},
      (SELECT COALESCE(SUM(d.${DbCols.totalSizeBytes}), 0) FROM $_docs d
        WHERE d.${DbCols.folderId} = f.${DbCols.id}) AS ${DbCols.totalSizeBytes}
    FROM $_folders f
  ''';

  @override
  AsyncResult<List<DocumentFolder>> getFolders({String? parentId}) {
    return guardResult(() async {
      final db = await _db.database;
      final rows = await db.rawQuery(
        '$_selectWithStats WHERE f.${DbCols.parentId} IS ? '
        'ORDER BY f.${DbCols.name} COLLATE NOCASE',
        [parentId],
      );
      return rows.map(DbMappers.folderFromRow).toList();
    });
  }

  @override
  AsyncResult<DocumentFolder> getFolderById(String id) {
    return guardResult(() async => _load(await _db.database, id));
  }

  @override
  AsyncResult<DocumentFolder> createFolder({
    required String name,
    String? parentId,
    FolderIcon icon = FolderIcon.folder,
    int? colorValue,
  }) {
    return guardResult(() async {
      final db = await _db.database;
      final now = _clock();
      final folder = DocumentFolder(
        id: IdGenerator.newId(),
        name: _validName(name),
        parentId: parentId,
        icon: icon,
        colorValue: colorValue,
        createdAt: now,
        updatedAt: now,
      );
      await db.transaction((txn) async {
        if (parentId != null) await _load(txn, parentId);
        await txn.insert(_folders, DbMappers.folderToRow(folder));
      });
      return _load(db, folder.id);
    });
  }

  @override
  AsyncResult<DocumentFolder> updateFolder(DocumentFolder folder) {
    return guardResult(() async {
      final db = await _db.database;
      final name = _validName(folder.name);
      await db.transaction((txn) async {
        final parentId = folder.parentId;
        if (parentId != null) {
          await _load(txn, parentId);
          final descendants = await _subtreeIds(txn, folder.id);
          if (descendants.contains(parentId)) {
            throw const ValidationException(
              'Una carpeta no puede moverse dentro de sí misma.',
            );
          }
        }
        final count = await txn.update(
          _folders,
          DbMappers.folderToRow(
            folder.copyWith(name: name, updatedAt: _clock()),
          ),
          where: '${DbCols.id} = ?',
          whereArgs: [folder.id],
        );
        if (count == 0) {
          throw NotFoundException('Carpeta ${folder.id} no encontrada');
        }
      });
      return _load(db, folder.id);
    });
  }

  @override
  AsyncResult<void> deleteFolder(String id, {bool deleteContents = false}) {
    return guardResult(() async {
      final db = await _db.database;
      final deletedDocIds = <String>[];

      await db.transaction((txn) async {
        await _load(txn, id);
        final subtree = await _subtreeIds(txn, id);
        final placeholders = List.filled(subtree.length, '?').join(',');

        if (deleteContents) {
          final rows = await txn.query(
            _docs,
            columns: [DbCols.id],
            where: '${DbCols.folderId} IN ($placeholders)',
            whereArgs: subtree,
          );
          deletedDocIds.addAll(rows.map((r) => r[DbCols.id]! as String));
        } else {
          // Rescata los documentos antes de que el CASCADE los elimine.
          await txn.update(
            _docs,
            {
              DbCols.folderId: null,
              DbCols.updatedAt: _clock().millisecondsSinceEpoch,
            },
            where: '${DbCols.folderId} IN ($placeholders)',
            whereArgs: subtree,
          );
        }
        // CASCADE: subcarpetas → documentos → páginas.
        await txn.delete(_folders, where: '${DbCols.id} = ?', whereArgs: [id]);
      });

      for (final docId in deletedDocIds) {
        await _storage.deleteDocumentDirectory(docId);
      }
    });
  }

  // ---------------------------------------------------------------------------

  Future<DocumentFolder> _load(DatabaseExecutor db, String id) async {
    final rows = await db.rawQuery(
      '$_selectWithStats WHERE f.${DbCols.id} = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) throw NotFoundException('Carpeta $id no encontrada');
    return DbMappers.folderFromRow(rows.first);
  }

  /// Id de la carpeta y de todas sus descendientes.
  Future<List<String>> _subtreeIds(DatabaseExecutor db, String id) async {
    final rows = await db.rawQuery(
      '''
      WITH RECURSIVE subtree(id) AS (
        SELECT ?
        UNION
        SELECT f.${DbCols.id} FROM $_folders f
        JOIN subtree s ON f.${DbCols.parentId} = s.id
      )
      SELECT id FROM subtree
      ''',
      [id],
    );
    return rows.map((r) => r['id']! as String).toList();
  }

  String _validName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre de la carpeta no puede estar vacío.');
    }
    return trimmed;
  }
}
