/// Constantes globales de la aplicación.
abstract final class AppConstants {
  static const String appName = 'GridScan';
  static const String appVersion = '1.0.0';

  // Base de datos local (sqflite)
  static const String databaseName = 'gridscan.db';
  static const int databaseVersion = 4;

  // Tablas
  static const String tableFolders = 'folders';
  static const String tableDocuments = 'documents';
  static const String tablePages = 'pages';
  static const String tablePdfHighlights = 'pdf_highlights';

  // Directorios dentro de getApplicationDocumentsDirectory()
  static const String documentsDirName = 'documents';
  static const String pagesDirName = 'pages';
  static const String thumbnailsDirName = 'thumbnails';
  static const String exportsDirName = 'exports';

  // Escaneo / exportación (valores por defecto de la pantalla Ajustes)
  static const int defaultScanDpi = 300;
  static const int jpegQuality = 92;

  /// A4 en milímetros (210 × 297).
  static const double a4WidthMm = 210;
  static const double a4HeightMm = 297;

  static const int recentDocumentsLimit = 10;
}
