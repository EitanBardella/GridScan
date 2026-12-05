import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/exceptions.dart';
import '../../domain/entities/pdf_highlight.dart';
import '../datasources/local_database_service.dart';

/// Subrayados del Modo Lectura guardados en SQLite (tabla `pdf_highlights`).
class PdfHighlightRepository {
  PdfHighlightRepository({required LocalDatabaseService database, Uuid? uuid})
      : _database = database,
        _uuid = uuid ?? const Uuid();

  final LocalDatabaseService _database;
  final Uuid _uuid;

  static const _table = AppConstants.tablePdfHighlights;

  /// Subrayados de un PDF ordenados por página y posición.
  Future<List<PdfHighlight>> forPdf(String pdfKey) => _guard(() async {
        final db = await _database.database;
        final rows = await db.query(
          _table,
          where: '${DbCols.pdfKey} = ?',
          whereArgs: [pdfKey],
          orderBy: '${DbCols.pageIndex}, ${DbCols.startOffset}',
        );
        return rows.map(_fromRow).toList();
      });

  Future<PdfHighlight> add({
    required String pdfKey,
    required String pdfName,
    required int pageIndex,
    required int start,
    required int end,
    required String text,
    String? note,
  }) =>
      _guard(() async {
        if (end <= start || text.trim().isEmpty) {
          throw const ValidationException('Selecciona el texto que quieres subrayar');
        }
        final highlight = PdfHighlight(
          id: _uuid.v4(),
          pdfKey: pdfKey,
          pdfName: pdfName,
          pageIndex: pageIndex,
          start: start,
          end: end,
          text: text,
          note: (note?.trim().isEmpty ?? true) ? null : note!.trim(),
          createdAt: DateTime.now(),
        );
        final db = await _database.database;
        await db.insert(_table, _toRow(highlight));
        return highlight;
      });

  Future<void> updateNote(String id, String? note) => _guard(() async {
        final db = await _database.database;
        await db.update(
          _table,
          {DbCols.note: (note?.trim().isEmpty ?? true) ? null : note!.trim()},
          where: '${DbCols.id} = ?',
          whereArgs: [id],
        );
      });

  Future<void> delete(String id) => _guard(() async {
        final db = await _database.database;
        await db.delete(_table, where: '${DbCols.id} = ?', whereArgs: [id]);
      });

  static Map<String, Object?> _toRow(PdfHighlight h) => {
        DbCols.id: h.id,
        DbCols.pdfKey: h.pdfKey,
        DbCols.pdfName: h.pdfName,
        DbCols.pageIndex: h.pageIndex,
        DbCols.startOffset: h.start,
        DbCols.endOffset: h.end,
        DbCols.text: h.text,
        DbCols.note: h.note,
        DbCols.createdAt: h.createdAt.millisecondsSinceEpoch,
      };

  static PdfHighlight _fromRow(Map<String, Object?> row) => PdfHighlight(
        id: row[DbCols.id]! as String,
        pdfKey: row[DbCols.pdfKey]! as String,
        pdfName: row[DbCols.pdfName]! as String,
        pageIndex: row[DbCols.pageIndex]! as int,
        start: row[DbCols.startOffset]! as int,
        end: row[DbCols.endOffset]! as int,
        text: row[DbCols.text]! as String,
        note: row[DbCols.note] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row[DbCols.createdAt]! as int),
      );

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppException {
      rethrow;
    } on DatabaseException catch (e) {
      throw LocalDatabaseException('No se pudieron guardar los subrayados', e);
    }
  }
}
