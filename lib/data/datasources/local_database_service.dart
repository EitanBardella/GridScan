import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/exceptions.dart';

/// Nombres de columnas compartidos entre el esquema y los mappers.
abstract final class DbCols {
  // folders
  static const String id = 'id';
  static const String name = 'name';
  static const String parentId = 'parent_id';
  static const String icon = 'icon';
  static const String colorValue = 'color_value';
  static const String createdAt = 'created_at';
  static const String updatedAt = 'updated_at';

  // documents
  static const String title = 'title';
  static const String folderId = 'folder_id';
  static const String kind = 'kind';
  static const String pdfPath = 'pdf_path';
  static const String pdfSizeBytes = 'pdf_size_bytes';
  static const String isSigned = 'is_signed';
  static const String isEncrypted = 'is_encrypted';
  static const String isFavorite = 'is_favorite';
  static const String pageCount = 'page_count';
  static const String totalSizeBytes = 'total_size_bytes';

  // pages
  static const String documentId = 'document_id';
  static const String pageOrder = 'page_order';
  static const String originalImagePath = 'original_image_path';
  static const String croppedImagePath = 'cropped_image_path';
  static const String processedImagePath = 'processed_image_path';
  static const String thumbnailPath = 'thumbnail_path';
  static const String filter = 'filter';
  static const String rotation = 'rotation_quarter_turns';
  static const String cropCorners = 'crop_corners';
  static const String ocrText = 'ocr_text';
  static const String widthPx = 'width_px';
  static const String heightPx = 'height_px';
  static const String fileSizeBytes = 'file_size_bytes';
  static const String brightness = 'brightness';
  static const String contrast = 'contrast';

  // folders (v3)
  static const String isLocked = 'is_locked';

  // pdf_highlights (v4)
  static const String pdfKey = 'pdf_key';
  static const String pdfName = 'pdf_name';
  static const String pageIndex = 'page_index';
  static const String startOffset = 'start_offset';
  static const String endOffset = 'end_offset';
  static const String text = 'text';
  static const String note = 'note';

  // columnas calculadas en consultas de carpetas
  static const String documentCount = 'document_count';
}

/// Acceso a la base de datos SQLite local.
///
/// La conexión se abre de forma perezosa en el primer acceso a [database].
/// En tests se puede inyectar `databaseFactoryFfi` e `inMemoryDatabasePath`.
class LocalDatabaseService {
  LocalDatabaseService({
    DatabaseFactory? factory,
    String? path,
  })  : _factory = factory,
        _path = path;

  final DatabaseFactory? _factory;
  final String? _path;
  Future<Database>? _opening;

  Future<Database> get database => _opening ??= _open();

  /// Ruta del archivo SQLite (para respaldos).
  Future<String> resolvePath() async =>
      _path ?? p.join(await (_factory ?? databaseFactory).getDatabasesPath(), AppConstants.databaseName);

  Future<Database> _open() async {
    try {
      final factory = _factory ?? databaseFactory;
      final path = await resolvePath();
      return await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: AppConstants.databaseVersion,
          onConfigure: _onConfigure,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
    } catch (e) {
      _opening = null;
      throw LocalDatabaseException('No se pudo abrir la base de datos', e);
    }
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }

  static Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    for (final statement in [...schema, ...highlightsSchema]) {
      batch.execute(statement);
    }
    await batch.commit(noResult: true);
  }

  /// Migraciones incrementales: cada `case` lleva de la versión N-1 a N.
  static Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    for (var v = oldVersion + 1; v <= newVersion; v++) {
      switch (v) {
        case 2:
          // v2: recorte manual no destructivo.
          await db.execute(
            'ALTER TABLE ${AppConstants.tablePages} '
            'ADD COLUMN ${DbCols.croppedImagePath} TEXT',
          );
        case 3:
          // v3: brillo/contraste manual y carpetas protegidas.
          await db.execute(
            'ALTER TABLE ${AppConstants.tablePages} '
            'ADD COLUMN ${DbCols.brightness} INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE ${AppConstants.tablePages} '
            'ADD COLUMN ${DbCols.contrast} INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute(
            'ALTER TABLE ${AppConstants.tableFolders} '
            'ADD COLUMN ${DbCols.isLocked} INTEGER NOT NULL DEFAULT 0',
          );
        case 4:
          // v4: subrayados del Modo Lectura del lector PDF.
          for (final statement in highlightsSchema) {
            await db.execute(statement);
          }
      }
    }
  }

  /// DDL del esquema actual (instalaciones nuevas).
  static const List<String> schema = [
    '''
    CREATE TABLE ${AppConstants.tableFolders} (
      ${DbCols.id} TEXT PRIMARY KEY,
      ${DbCols.name} TEXT NOT NULL,
      ${DbCols.parentId} TEXT REFERENCES ${AppConstants.tableFolders}(${DbCols.id}) ON DELETE CASCADE,
      ${DbCols.icon} TEXT NOT NULL,
      ${DbCols.colorValue} INTEGER,
      ${DbCols.isLocked} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.createdAt} INTEGER NOT NULL,
      ${DbCols.updatedAt} INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE ${AppConstants.tableDocuments} (
      ${DbCols.id} TEXT PRIMARY KEY,
      ${DbCols.title} TEXT NOT NULL,
      ${DbCols.folderId} TEXT REFERENCES ${AppConstants.tableFolders}(${DbCols.id}) ON DELETE CASCADE,
      ${DbCols.kind} TEXT NOT NULL,
      ${DbCols.pdfPath} TEXT,
      ${DbCols.pdfSizeBytes} INTEGER,
      ${DbCols.isSigned} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.isEncrypted} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.isFavorite} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.pageCount} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.totalSizeBytes} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.createdAt} INTEGER NOT NULL,
      ${DbCols.updatedAt} INTEGER NOT NULL
    )''',
    '''
    CREATE TABLE ${AppConstants.tablePages} (
      ${DbCols.id} TEXT PRIMARY KEY,
      ${DbCols.documentId} TEXT NOT NULL REFERENCES ${AppConstants.tableDocuments}(${DbCols.id}) ON DELETE CASCADE,
      ${DbCols.pageOrder} INTEGER NOT NULL,
      ${DbCols.originalImagePath} TEXT NOT NULL,
      ${DbCols.croppedImagePath} TEXT,
      ${DbCols.processedImagePath} TEXT,
      ${DbCols.thumbnailPath} TEXT,
      ${DbCols.filter} TEXT NOT NULL,
      ${DbCols.rotation} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.cropCorners} TEXT,
      ${DbCols.ocrText} TEXT,
      ${DbCols.widthPx} INTEGER,
      ${DbCols.heightPx} INTEGER,
      ${DbCols.fileSizeBytes} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.brightness} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.contrast} INTEGER NOT NULL DEFAULT 0,
      ${DbCols.createdAt} INTEGER NOT NULL
    )''',
    'CREATE INDEX idx_folders_parent_id ON ${AppConstants.tableFolders}(${DbCols.parentId})',
    'CREATE INDEX idx_documents_folder_id ON ${AppConstants.tableDocuments}(${DbCols.folderId})',
    'CREATE INDEX idx_documents_updated_at ON ${AppConstants.tableDocuments}(${DbCols.updatedAt} DESC)',
    'CREATE INDEX idx_documents_title ON ${AppConstants.tableDocuments}(${DbCols.title} COLLATE NOCASE)',
    'CREATE INDEX idx_pages_document_order ON ${AppConstants.tablePages}(${DbCols.documentId}, ${DbCols.pageOrder})',
    // Índice parcial: solo páginas con OCR, que son las que participan en la búsqueda.
    'CREATE INDEX idx_pages_ocr_text ON ${AppConstants.tablePages}(${DbCols.ocrText} COLLATE NOCASE) '
        'WHERE ${DbCols.ocrText} IS NOT NULL',
  ];

  /// Tabla de subrayados (v4). Independiente de `documents`: los PDFs del
  /// lector pueden venir de fuera de la biblioteca.
  static const List<String> highlightsSchema = [
    '''
    CREATE TABLE ${AppConstants.tablePdfHighlights} (
      ${DbCols.id} TEXT PRIMARY KEY,
      ${DbCols.pdfKey} TEXT NOT NULL,
      ${DbCols.pdfName} TEXT NOT NULL,
      ${DbCols.pageIndex} INTEGER NOT NULL,
      ${DbCols.startOffset} INTEGER NOT NULL,
      ${DbCols.endOffset} INTEGER NOT NULL,
      ${DbCols.text} TEXT NOT NULL,
      ${DbCols.note} TEXT,
      ${DbCols.createdAt} INTEGER NOT NULL
    )''',
    'CREATE INDEX idx_pdf_highlights_key_page ON ${AppConstants.tablePdfHighlights}(${DbCols.pdfKey}, ${DbCols.pageIndex})',
  ];
}
