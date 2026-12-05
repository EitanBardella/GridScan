import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../../core/errors/exceptions.dart';
import '../datasources/file_storage_service.dart';
import '../datasources/local_database_service.dart';
import 'signature_store.dart';

/// Resumen de un respaldo creado o restaurado.
class BackupSummary {
  const BackupSummary({required this.path, required this.files, required this.sizeBytes, this.createdAt});

  /// `.zip` generado (exportar) o leído (restaurar).
  final String path;

  /// Archivos de `documents/` y `signatures/` incluidos.
  final int files;
  final int sizeBytes;

  /// Fecha del respaldo según su manifiesto.
  final DateTime? createdAt;
}

/// Respaldo local completo en un `.zip`:
///
/// ```
/// manifest.json        app, versión de esquema, ruta raíz original
/// gridscan.db          base de datos SQLite
/// documents/…          imágenes, miniaturas y PDFs de cada documento
/// signatures/…         firmas guardadas
/// ```
///
/// Las rutas de las páginas se guardan absolutas en la base de datos; al
/// restaurar se reescriben a la raíz del dispositivo actual.
class BackupService {
  BackupService({required LocalDatabaseService database, required FileStorageService storage})
      : _database = database,
        _storage = storage;

  final LocalDatabaseService _database;
  final FileStorageService _storage;

  static const String manifestName = 'manifest.json';
  static const String databaseEntry = 'gridscan.db';
  static const String _appId = 'GridScan';
  static const List<String> _dataDirs = [AppConstants.documentsDirName, SignatureStore.directoryName];

  /// Raíz de datos de la app (padre de `documents/`).
  Future<Directory> _base() async => (await _storage.documentsRoot()).parent;

  /// Crea el respaldo en [outputPath] (o en un temporal) y lo devuelve.
  Future<BackupSummary> export({String? outputPath, DateTime? now}) async {
    final base = await _base();
    final dbPath = await _database.resolvePath();
    final out = outputPath ??
        p.join((await Directory.systemTemp.createTemp('gridscan_backup_')).path,
            'GridScan_respaldo_${_stamp(now ?? DateTime.now())}.zip');
    // Cerrar vuelca el WAL al archivo principal: la copia queda consistente.
    // La conexión se reabre sola en el siguiente acceso.
    await _database.close();
    final manifest = jsonEncode({
      'app': _appId,
      'format': 1,
      'dbVersion': AppConstants.databaseVersion,
      'appVersion': AppConstants.appVersion,
      'root': base.path,
      'createdAt': (now ?? DateTime.now()).toIso8601String(),
    });
    try {
      final files = await Isolate.run(() => _writeZip(out, dbPath, base.path, manifest));
      return BackupSummary(path: out, files: files, sizeBytes: await File(out).length(), createdAt: now);
    } on AppException {
      rethrow;
    } catch (e) {
      throw FileStorageException('No se pudo crear el respaldo', e);
    }
  }

  static Future<int> _writeZip(String out, String dbPath, String basePath, String manifest) async {
    if (!File(dbPath).existsSync()) {
      throw const FileStorageException('No hay base de datos que respaldar');
    }
    final zip = ZipFileEncoder()..create(out);
    var count = 0;
    try {
      zip.addArchiveFile(ArchiveFile.string(manifestName, manifest));
      await zip.addFile(File(dbPath), databaseEntry, ZipFileEncoder.gzip);
      for (final name in _dataDirs) {
        final dir = Directory(p.join(basePath, name));
        if (!dir.existsSync()) continue;
        await for (final f in dir.list(recursive: true, followLinks: false)) {
          if (f is! File) continue;
          final rel = p.relative(f.path, from: basePath);
          // Imágenes y PDFs ya están comprimidos: se guardan sin deflate.
          await zip.addFile(f, p.posix.joinAll(p.split(rel)), ZipFileEncoder.store);
          count++;
        }
      }
    } finally {
      await zip.close();
    }
    return count;
  }

  /// Sustituye la biblioteca actual por la del respaldo [zipPath].
  ///
  /// Se extrae y valida primero en una carpeta temporal: si el `.zip` no es
  /// válido, la biblioteca actual no se toca.
  Future<BackupSummary> restore(String zipPath) async {
    final base = await _base();
    final staging = Directory(p.join(base.path, '.restore_tmp'));
    if (staging.existsSync()) await staging.delete(recursive: true);
    final _Staged staged;
    try {
      staged = await Isolate.run(() => _extract(zipPath, staging.path));
    } on AppException {
      if (staging.existsSync()) await staging.delete(recursive: true);
      rethrow;
    } catch (e) {
      if (staging.existsSync()) await staging.delete(recursive: true);
      throw ValidationException('El archivo no es un respaldo de GridScan válido', e);
    }

    final dbPath = await _database.resolvePath();
    await _database.close();
    try {
      for (final name in _dataDirs) {
        final current = Directory(p.join(base.path, name));
        if (current.existsSync()) await current.delete(recursive: true);
        final restored = Directory(p.join(staging.path, name));
        if (restored.existsSync()) await restored.rename(current.path);
      }
      await Directory(p.join(base.path, AppConstants.documentsDirName)).create(recursive: true);
      for (final suffix in ['-wal', '-shm', '-journal']) {
        final f = File('$dbPath$suffix');
        if (f.existsSync()) await f.delete();
      }
      await File(dbPath).parent.create(recursive: true);
      await File(p.join(staging.path, databaseEntry)).copy(dbPath);
    } on FileSystemException catch (e) {
      throw FileStorageException('No se pudo restaurar el respaldo', e);
    } finally {
      if (staging.existsSync()) await staging.delete(recursive: true);
    }

    await _rewritePaths(staged.root, base.path);
    return BackupSummary(
      path: zipPath,
      files: staged.files,
      sizeBytes: await File(zipPath).length(),
      createdAt: staged.createdAt,
    );
  }

  static Future<_Staged> _extract(String zipPath, String stagingPath) async {
    final input = InputFileStream(zipPath);
    try {
      final archive = ZipDecoder().decodeStream(input);
      final manifestFile = archive.findFile(manifestName);
      if (manifestFile == null || archive.findFile(databaseEntry) == null) {
        throw const ValidationException('El archivo no es un respaldo de GridScan');
      }
      final manifest = jsonDecode(utf8.decode(manifestFile.content));
      if (manifest is! Map || manifest['app'] != _appId) {
        throw const ValidationException('El archivo no es un respaldo de GridScan');
      }
      final dbVersion = manifest['dbVersion'];
      if (dbVersion is! int || dbVersion > AppConstants.databaseVersion) {
        throw const ValidationException('El respaldo es de una versión más reciente de GridScan. Actualiza la app.');
      }

      var files = 0;
      for (final entry in archive) {
        if (!entry.isFile || entry.name == manifestName) continue;
        final name = entry.name.replaceAll('\\', '/');
        final parts = p.posix.split(name);
        final allowed = name == databaseEntry || (parts.length > 1 && _dataDirs.contains(parts.first));
        // Nada fuera de las carpetas conocidas (evita path traversal).
        if (!allowed || p.posix.isAbsolute(name) || parts.contains('..') || entry.isSymbolicLink) {
          throw ValidationException('Entrada no permitida en el respaldo: $name');
        }
        final target = File(p.joinAll([stagingPath, ...parts]));
        target.parent.createSync(recursive: true);
        final out = OutputFileStream(target.path);
        entry.writeContent(out);
        await out.close();
        if (name != databaseEntry) files++;
      }
      return _Staged(
        root: manifest['root'] as String?,
        files: files,
        createdAt: DateTime.tryParse('${manifest['createdAt']}'),
      );
    } finally {
      await input.close();
    }
  }

  /// Rutas absolutas guardadas con la raíz [oldRoot] → [newRoot].
  Future<void> _rewritePaths(String? oldRoot, String newRoot) async {
    final db = await _database.database;
    String? fix(Object? value) {
      if (value is! String) return null;
      final relocated = relocatePath(value, oldRoot: oldRoot, newRoot: newRoot);
      return relocated == value ? null : relocated;
    }

    await db.transaction((txn) async {
      const pageCols = [
        DbCols.originalImagePath,
        DbCols.croppedImagePath,
        DbCols.processedImagePath,
        DbCols.thumbnailPath,
      ];
      for (final row in await txn.query(AppConstants.tablePages, columns: [DbCols.id, ...pageCols])) {
        final changes = <String, Object?>{
          for (final c in pageCols) c: fix(row[c]),
        }..removeWhere((_, v) => v == null);
        if (changes.isNotEmpty) {
          await txn.update(AppConstants.tablePages, changes, where: '${DbCols.id} = ?', whereArgs: [row[DbCols.id]]);
        }
      }
      for (final row in await txn.query(AppConstants.tableDocuments, columns: [DbCols.id, DbCols.pdfPath])) {
        if (fix(row[DbCols.pdfPath]) case final v?) {
          await txn.update(AppConstants.tableDocuments, {DbCols.pdfPath: v},
              where: '${DbCols.id} = ?', whereArgs: [row[DbCols.id]]);
        }
      }
    });
  }

  /// Traslada [path] de [oldRoot] a [newRoot]. Si no cuelga de [oldRoot]
  /// (p. ej. respaldo hecho en otro sistema), se localiza por la carpeta
  /// `documents/` o `signatures/`.
  static String relocatePath(String path, {required String? oldRoot, required String newRoot}) {
    final normalized = path.replaceAll('\\', '/');
    final root = oldRoot?.replaceAll('\\', '/');
    String? rel;
    if (root != null && p.posix.isWithin(root, normalized)) {
      rel = p.posix.relative(normalized, from: root);
    } else {
      final parts = p.posix.split(normalized);
      final i = parts.lastIndexWhere(_dataDirs.contains);
      if (i >= 0) rel = p.posix.joinAll(parts.sublist(i));
    }
    if (rel == null) return path;
    return p.joinAll([newRoot, ...p.posix.split(rel)]);
  }

  static String _stamp(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}_${two(d.hour)}${two(d.minute)}';
  }
}

class _Staged {
  const _Staged({required this.root, required this.files, required this.createdAt});

  final String? root;
  final int files;
  final DateTime? createdAt;
}
