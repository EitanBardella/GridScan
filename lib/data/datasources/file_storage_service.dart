import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/exceptions.dart';

/// Resultado de eliminar archivos huérfanos.
class OrphanCleanupResult {
  const OrphanCleanupResult({required this.deletedFiles, required this.freedBytes});

  final int deletedFiles;
  final int freedBytes;
}

/// Almacenamiento de imágenes de páginas en disco.
///
/// Estructura (dentro de `ApplicationDocumentsDirectory`):
/// ```
/// documents/{documentId}/pages/{pageId}_original.{ext}
/// documents/{documentId}/pages/{pageId}_processed.jpg
/// documents/{documentId}/thumbnails/{pageId}.jpg
/// ```
class FileStorageService {
  FileStorageService({Future<Directory> Function()? rootDirectory})
      : _rootDirectory = rootDirectory ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _rootDirectory;
  Directory? _documentsRoot;

  /// Ancho máximo por defecto de las miniaturas para grillas y listas.
  static const int thumbnailMaxWidth = 320;
  static const int thumbnailQuality = 75;

  static final RegExp _safeId = RegExp(r'^[A-Za-z0-9_-]+$');

  // ---------------------------------------------------------------------------
  // Directorios
  // ---------------------------------------------------------------------------

  /// Raíz `documents/` donde vive una carpeta por documento.
  Future<Directory> documentsRoot() async {
    final cached = _documentsRoot;
    if (cached != null) return cached;
    return _guard('No se pudo preparar el almacenamiento', () async {
      final base = await _rootDirectory();
      final dir = Directory(p.join(base.path, AppConstants.documentsDirName));
      await dir.create(recursive: true);
      return _documentsRoot = dir;
    });
  }

  /// Carpeta aislada de un documento (se crea si no existe).
  Future<Directory> documentDirectory(String documentId) async {
    _checkId(documentId);
    final root = await documentsRoot();
    final dir = Directory(p.join(root.path, documentId));
    await _guard('No se pudo crear la carpeta del documento', () async {
      await Directory(p.join(dir.path, AppConstants.pagesDirName))
          .create(recursive: true);
      await Directory(p.join(dir.path, AppConstants.thumbnailsDirName))
          .create(recursive: true);
    });
    return dir;
  }

  // ---------------------------------------------------------------------------
  // Imágenes
  // ---------------------------------------------------------------------------

  /// Guarda la captura original de una página y devuelve su ruta.
  Future<String> saveOriginalImage({
    required String documentId,
    required String pageId,
    required Uint8List bytes,
    String extension = 'jpg',
    String? version,
  }) {
    return _writePageFile(documentId, '${_id(pageId)}_original${_suffix(version)}.$extension', bytes);
  }

  /// Copia una imagen existente (galería, cámara) como original de la página.
  Future<String> importOriginalImage({
    required String documentId,
    required String pageId,
    required String sourcePath,
  }) async {
    final ext = p.extension(sourcePath).replaceFirst('.', '').toLowerCase();
    final bytes = await _guard(
      'No se pudo leer la imagen de origen',
      () => File(sourcePath).readAsBytes(),
    );
    return saveOriginalImage(
      documentId: documentId,
      pageId: pageId,
      bytes: bytes,
      extension: ext.isEmpty ? 'jpg' : ext,
    );
  }

  /// Guarda la imagen procesada (recorte + rotación + filtro).
  ///
  /// [version] produce un nombre nuevo en cada reprocesado, de modo que la
  /// caché de imágenes de Flutter nunca muestre una versión anterior; el
  /// repositorio borra el archivo previo al persistir la página.
  Future<String> saveProcessedImage({
    required String documentId,
    required String pageId,
    required Uint8List bytes,
    String? version,
  }) {
    return _writePageFile(
      documentId,
      '${_id(pageId)}_processed${_suffix(version)}.jpg',
      bytes,
    );
  }

  /// Guarda un recorte manual (base no destructiva para los filtros).
  Future<String> saveCroppedImage({
    required String documentId,
    required String pageId,
    required Uint8List bytes,
    String? version,
  }) {
    return _writePageFile(
      documentId,
      '${_id(pageId)}_crop${_suffix(version)}.jpg',
      bytes,
    );
  }

  /// Guarda el PDF exportado de un documento en su carpeta.
  Future<String> savePdf({
    required String documentId,
    required Uint8List bytes,
    String? version,
  }) async {
    final dir = await documentDirectory(documentId);
    final path = p.join(dir.path, '${_id(documentId)}_export${_suffix(version)}.pdf');
    await _guard('No se pudo guardar el PDF', () async {
      await File(path).writeAsBytes(bytes, flush: true);
    });
    return path;
  }

  /// Carpeta de la app fuera de `documents/` (no la toca la limpieza de
  /// huérfanos). Se usa para las firmas guardadas.
  Future<Directory> appDirectory(String name) {
    _checkId(name);
    return _guard('No se pudo preparar el almacenamiento', () async {
      final base = await _rootDirectory();
      final dir = Directory(p.join(base.path, name));
      await dir.create(recursive: true);
      return dir;
    });
  }

  /// Escribe [bytes] en un archivo temporal llamado [name] (p. ej. para
  /// compartir un PDF o un TXT).
  Future<String> writeTempFile(String name, List<int> bytes) {
    return _guard('No se pudo preparar el archivo temporal', () async {
      final dir = await Directory.systemTemp.createTemp('gridscan_');
      final file = File(p.join(dir.path, name));
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    });
  }

  /// Archivo temporal (fuera de las carpetas de documentos), p. ej. para
  /// entregar una imagen al recortador nativo.
  Future<String> writeTempImage(String name, Uint8List bytes) {
    return _guard('No se pudo preparar la imagen temporal', () async {
      final dir = await Directory.systemTemp.createTemp('gridscan_');
      final file = File(p.join(dir.path, name));
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    });
  }

  /// Genera una miniatura JPEG liviana a partir de [sourcePath].
  ///
  /// El redimensionado se hace en un isolate para no bloquear la UI.
  Future<String> generateThumbnail({
    required String documentId,
    required String pageId,
    required String sourcePath,
    int maxWidth = thumbnailMaxWidth,
    String? version,
  }) async {
    final dir = await documentDirectory(documentId);
    final target = p.join(
      dir.path,
      AppConstants.thumbnailsDirName,
      '${_id(pageId)}${_suffix(version)}.jpg',
    );
    final source = await _guard(
      'No se pudo leer la imagen para la miniatura',
      () => File(sourcePath).readAsBytes(),
    );
    final encoded = await Isolate.run(
      () => _resizeToJpeg(source, maxWidth, thumbnailQuality),
    );
    if (encoded == null) {
      throw FileStorageException('Formato de imagen no soportado: $sourcePath');
    }
    await _guard('No se pudo guardar la miniatura', () async {
      await File(target).writeAsBytes(encoded, flush: true);
    });
    return target;
  }

  static Uint8List? _resizeToJpeg(Uint8List bytes, int maxWidth, int quality) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final oriented = img.bakeOrientation(decoded);
    final resized = oriented.width > maxWidth
        ? img.copyResize(
            oriented,
            width: maxWidth,
            interpolation: img.Interpolation.average,
          )
        : oriented;
    return img.encodeJpg(resized, quality: quality);
  }

  // ---------------------------------------------------------------------------
  // Tamaños
  // ---------------------------------------------------------------------------

  /// Tamaño en bytes de un archivo (0 si no existe o es `null`).
  Future<int> fileSize(String? path) async {
    if (path == null) return 0;
    final file = File(path);
    return await file.exists() ? file.length() : 0;
  }

  /// Suma de tamaños de varios archivos, ignorando duplicados y `null`.
  Future<int> filesSize(Iterable<String?> paths) async {
    var total = 0;
    for (final path in paths.whereType<String>().toSet()) {
      total += await fileSize(path);
    }
    return total;
  }

  /// Tamaño total en bytes de la carpeta de un documento.
  Future<int> documentSize(String documentId) async {
    _checkId(documentId);
    final root = await documentsRoot();
    return _guard(
      'No se pudo calcular el tamaño del documento',
      () => _directorySize(Directory(p.join(root.path, documentId))),
    );
  }

  Future<int> _directorySize(Directory dir) async {
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  // ---------------------------------------------------------------------------
  // Borrado
  // ---------------------------------------------------------------------------

  /// Elimina un archivo si existe. Devuelve los bytes liberados.
  Future<int> deleteFile(String? path) async {
    if (path == null) return 0;
    return _guard('No se pudo eliminar el archivo', () async {
      final file = File(path);
      if (!await file.exists()) return 0;
      final size = await file.length();
      await file.delete();
      return size;
    });
  }

  Future<int> deleteFiles(Iterable<String?> paths) async {
    var freed = 0;
    for (final path in paths.whereType<String>().toSet()) {
      freed += await deleteFile(path);
    }
    return freed;
  }

  /// Elimina la carpeta completa de un documento. Devuelve los bytes liberados.
  Future<int> deleteDocumentDirectory(String documentId) async {
    _checkId(documentId);
    final root = await documentsRoot();
    final dir = Directory(p.join(root.path, documentId));
    return _guard('No se pudo eliminar la carpeta del documento', () async {
      if (!await dir.exists()) return 0;
      final size = await _directorySize(dir);
      await dir.delete(recursive: true);
      return size;
    });
  }

  /// Elimina carpetas de documentos que ya no existen en la base de datos y
  /// archivos que ninguna página referencia.
  Future<OrphanCleanupResult> deleteOrphans({
    required Set<String> validDocumentIds,
    required Set<String> referencedPaths,
  }) async {
    final root = await documentsRoot();
    final referenced = referencedPaths.map(p.normalize).toSet();
    var files = 0;
    var bytes = 0;

    await _guard('No se pudieron limpiar los archivos huérfanos', () async {
      await for (final entity in root.list(followLinks: false)) {
        final name = p.basename(entity.path);
        if (entity is Directory && !validDocumentIds.contains(name)) {
          await for (final f in entity.list(recursive: true, followLinks: false)) {
            if (f is File) {
              files++;
              bytes += await f.length();
            }
          }
          await entity.delete(recursive: true);
        } else if (entity is Directory) {
          await for (final f in entity.list(recursive: true, followLinks: false)) {
            if (f is File && !referenced.contains(p.normalize(f.path))) {
              files++;
              bytes += await f.length();
              await f.delete();
            }
          }
        } else if (entity is File) {
          files++;
          bytes += await entity.length();
          await entity.delete();
        }
      }
    });

    return OrphanCleanupResult(deletedFiles: files, freedBytes: bytes);
  }

  // ---------------------------------------------------------------------------
  // Internos
  // ---------------------------------------------------------------------------

  Future<String> _writePageFile(
    String documentId,
    String fileName,
    Uint8List bytes,
  ) async {
    final dir = await documentDirectory(documentId);
    final path = p.join(dir.path, AppConstants.pagesDirName, fileName);
    await _guard('No se pudo guardar la imagen', () async {
      await File(path).writeAsBytes(bytes, flush: true);
    });
    return path;
  }

  String _suffix(String? version) => version == null ? '' : '_${_id(version)}';

  String _id(String id) {
    _checkId(id);
    return id;
  }

  /// Evita path traversal: los ids solo pueden contener [A-Za-z0-9_-].
  void _checkId(String id) {
    if (!_safeId.hasMatch(id)) {
      throw FileStorageException('Identificador no válido: "$id"');
    }
  }

  Future<T> _guard<T>(String message, Future<T> Function() action) async {
    try {
      return await action();
    } on AppException {
      rethrow;
    } on FileSystemException catch (e) {
      throw FileStorageException(message, e);
    }
  }
}
