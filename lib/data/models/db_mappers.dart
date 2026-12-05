import 'dart:convert';

import '../../domain/domain.dart';
import '../datasources/local_database_service.dart';

/// Conversión entre filas SQLite y entidades de dominio.
///
/// Fechas: milisegundos desde epoch (UTC). Booleanos: 0/1.
abstract final class DbMappers {
  static int _ts(DateTime d) => d.millisecondsSinceEpoch;
  static DateTime _date(Object? v) =>
      DateTime.fromMillisecondsSinceEpoch(v! as int);
  static int _bool(bool v) => v ? 1 : 0;
  static bool _toBool(Object? v) => (v as int? ?? 0) != 0;

  // --- Folder ----------------------------------------------------------------

  static Map<String, Object?> folderToRow(DocumentFolder f) => {
        DbCols.id: f.id,
        DbCols.name: f.name,
        DbCols.parentId: f.parentId,
        DbCols.icon: f.icon.storageKey,
        DbCols.colorValue: f.colorValue,
        DbCols.isLocked: _bool(f.isLocked),
        DbCols.createdAt: _ts(f.createdAt),
        DbCols.updatedAt: _ts(f.updatedAt),
      };

  static DocumentFolder folderFromRow(Map<String, Object?> r) => DocumentFolder(
        id: r[DbCols.id]! as String,
        name: r[DbCols.name]! as String,
        parentId: r[DbCols.parentId] as String?,
        icon: FolderIcon.fromStorageKey(r[DbCols.icon] as String?),
        colorValue: r[DbCols.colorValue] as int?,
        isLocked: _toBool(r[DbCols.isLocked]),
        documentCount: r[DbCols.documentCount] as int? ?? 0,
        totalSizeBytes: r[DbCols.totalSizeBytes] as int? ?? 0,
        createdAt: _date(r[DbCols.createdAt]),
        updatedAt: _date(r[DbCols.updatedAt]),
      );

  // --- Document --------------------------------------------------------------

  /// `page_count` y `total_size_bytes` no se escriben aquí: los recalcula el
  /// repositorio a partir de la tabla `pages`.
  static Map<String, Object?> documentToRow(DocumentProject d) => {
        DbCols.id: d.id,
        DbCols.title: d.title,
        DbCols.folderId: d.folderId,
        DbCols.kind: d.kind.storageKey,
        DbCols.pdfPath: d.pdfPath,
        DbCols.pdfSizeBytes: d.pdfSizeBytes,
        DbCols.isSigned: _bool(d.isSigned),
        DbCols.isEncrypted: _bool(d.isEncrypted),
        DbCols.isFavorite: _bool(d.isFavorite),
        DbCols.createdAt: _ts(d.createdAt),
        DbCols.updatedAt: _ts(d.updatedAt),
      };

  static DocumentProject documentFromRow(
    Map<String, Object?> r,
    List<ScannedPage> pages,
  ) =>
      DocumentProject(
        id: r[DbCols.id]! as String,
        title: r[DbCols.title]! as String,
        folderId: r[DbCols.folderId] as String?,
        kind: DocumentKind.fromStorageKey(r[DbCols.kind] as String?),
        pages: pages,
        pdfPath: r[DbCols.pdfPath] as String?,
        pdfSizeBytes: r[DbCols.pdfSizeBytes] as int?,
        isSigned: _toBool(r[DbCols.isSigned]),
        isEncrypted: _toBool(r[DbCols.isEncrypted]),
        isFavorite: _toBool(r[DbCols.isFavorite]),
        createdAt: _date(r[DbCols.createdAt]),
        updatedAt: _date(r[DbCols.updatedAt]),
      );

  // --- Page ------------------------------------------------------------------

  static Map<String, Object?> pageToRow(ScannedPage pg) => {
        DbCols.id: pg.id,
        DbCols.documentId: pg.documentId,
        DbCols.pageOrder: pg.order,
        DbCols.originalImagePath: pg.originalImagePath,
        DbCols.croppedImagePath: pg.croppedImagePath,
        DbCols.processedImagePath: pg.processedImagePath,
        DbCols.thumbnailPath: pg.thumbnailPath,
        DbCols.filter: pg.filter.storageKey,
        DbCols.rotation: pg.rotationQuarterTurns,
        DbCols.cropCorners: _encodeCorners(pg.cropCorners),
        DbCols.ocrText: pg.ocrText,
        DbCols.widthPx: pg.widthPx,
        DbCols.heightPx: pg.heightPx,
        DbCols.fileSizeBytes: pg.fileSizeBytes,
        DbCols.brightness: pg.brightness,
        DbCols.contrast: pg.contrast,
        DbCols.createdAt: _ts(pg.createdAt),
      };

  static ScannedPage pageFromRow(Map<String, Object?> r) => ScannedPage(
        id: r[DbCols.id]! as String,
        documentId: r[DbCols.documentId]! as String,
        order: r[DbCols.pageOrder]! as int,
        originalImagePath: r[DbCols.originalImagePath]! as String,
        croppedImagePath: r[DbCols.croppedImagePath] as String?,
        processedImagePath: r[DbCols.processedImagePath] as String?,
        thumbnailPath: r[DbCols.thumbnailPath] as String?,
        filter: ScanFilterType.fromStorageKey(r[DbCols.filter] as String?),
        rotationQuarterTurns: r[DbCols.rotation] as int? ?? 0,
        cropCorners: _decodeCorners(r[DbCols.cropCorners] as String?),
        ocrText: r[DbCols.ocrText] as String?,
        widthPx: r[DbCols.widthPx] as int?,
        heightPx: r[DbCols.heightPx] as int?,
        fileSizeBytes: r[DbCols.fileSizeBytes] as int? ?? 0,
        brightness: r[DbCols.brightness] as int? ?? 0,
        contrast: r[DbCols.contrast] as int? ?? 0,
        createdAt: _date(r[DbCols.createdAt]),
      );

  static String? _encodeCorners(List<CropPoint>? corners) => corners == null
      ? null
      : jsonEncode([for (final c in corners) [c.x, c.y]]);

  static List<CropPoint>? _decodeCorners(String? json) {
    if (json == null) return null;
    final list = jsonDecode(json) as List<dynamic>;
    return [
      for (final e in list)
        CropPoint(
          ((e as List<dynamic>)[0] as num).toDouble(),
          (e[1] as num).toDouble(),
        ),
    ];
  }
}
