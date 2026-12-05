import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/result.dart';
import 'package:gridscan/data/datasources/file_storage_service.dart';
import 'package:gridscan/data/datasources/local_database_service.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Entorno aislado por test: SQLite (FFI) en un archivo temporal y
/// almacenamiento de imágenes en un directorio temporal.
class TestEnv {
  TestEnv._(this.root, this.database, this.storage);

  final Directory root;
  final LocalDatabaseService database;
  final FileStorageService storage;

  /// Reloj determinista que avanza 1 minuto en cada lectura.
  DateTime _now = DateTime(2026, 3, 14, 10);
  DateTime clock() => _now = _now.add(const Duration(minutes: 1));

  static Future<TestEnv> create() async {
    sqfliteFfiInit();
    final root = await Directory.systemTemp.createTemp('gridscan_test_');
    final env = TestEnv._(
      root,
      LocalDatabaseService(
        factory: databaseFactoryFfi,
        path: p.join(root.path, 'test.db'),
      ),
      FileStorageService(rootDirectory: () async => root),
    );
    addTearDown(env.dispose);
    return env;
  }

  Future<void> dispose() async {
    await database.close();
    if (await root.exists()) await root.delete(recursive: true);
  }

  /// Crea una página con imagen original (y opcionalmente miniatura) en disco.
  Future<ScannedPage> makePage(
    String documentId,
    String pageId, {
    int order = 0,
    int width = 800,
    int height = 1000,
    bool withThumbnail = true,
    String? ocr,
  }) async {
    final original = await storage.saveOriginalImage(
      documentId: documentId,
      pageId: pageId,
      bytes: jpeg(width, height),
    );
    final thumb = withThumbnail
        ? await storage.generateThumbnail(
            documentId: documentId,
            pageId: pageId,
            sourcePath: original,
          )
        : null;
    return ScannedPage(
      id: pageId,
      documentId: documentId,
      order: order,
      originalImagePath: original,
      thumbnailPath: thumb,
      ocrText: ocr,
      createdAt: DateTime(2026, 3, 14),
    );
  }

  DocumentProject makeDocument(
    String id, {
    String title = 'Documento',
    List<ScannedPage> pages = const [],
    String? folderId,
  }) {
    final now = DateTime(2026, 3, 14);
    return DocumentProject(
      id: id,
      title: title,
      folderId: folderId,
      pages: pages,
      createdAt: now,
      updatedAt: now,
    );
  }
}

/// JPEG con ruido para que su tamaño dependa de las dimensiones.
Uint8List jpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (final px in image) {
    px
      ..r = (px.x * 7 + px.y * 13) % 256
      ..g = (px.x * px.y) % 256
      ..b = (px.x + px.y) % 256;
  }
  return img.encodeJpg(image, quality: 90);
}

Future<int> diskSize(Iterable<String?> paths) async {
  var total = 0;
  for (final path in paths.whereType<String>().toSet()) {
    total += await File(path).length();
  }
  return total;
}

T expectSuccess<T>(Result<T> result) {
  if (result case Failed(:final failure)) {
    fail('Se esperaba Success y llegó ${failure.runtimeType}: ${failure.message}');
  }
  return (result as Success<T>).value;
}
