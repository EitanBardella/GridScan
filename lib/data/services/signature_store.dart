import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../../core/errors/exceptions.dart';
import '../datasources/file_storage_service.dart';

/// Firma guardada (PNG con fondo transparente).
class SavedSignature {
  const SavedSignature({required this.path, required this.width, required this.height, required this.createdAt});

  final String path;
  final int width;
  final int height;
  final DateTime createdAt;

  double get aspectRatio => height == 0 ? 3 : width / height;

  Future<Uint8List> read() => File(path).readAsBytes();
}

/// Firmas manuscritas reutilizables, en `{appDocs}/signatures/`.
class SignatureStore {
  SignatureStore({required FileStorageService storage, DateTime Function()? clock})
      : _storage = storage,
        _clock = clock ?? DateTime.now;

  static const String directoryName = 'signatures';
  static const int maxSaved = 6;

  final FileStorageService _storage;
  final DateTime Function() _clock;

  /// Firmas guardadas, la más reciente primero.
  Future<List<SavedSignature>> list() async {
    final dir = await _storage.appDirectory(directoryName);
    final files = <File>[
      await for (final e in dir.list()) if (e is File && e.path.toLowerCase().endsWith('.png')) e,
    ];
    final result = <SavedSignature>[];
    for (final f in files) {
      final bytes = await f.readAsBytes();
      final info = img.PngDecoder().startDecode(bytes);
      if (info == null) continue;
      result.add(SavedSignature(
        path: f.path,
        width: info.width,
        height: info.height,
        createdAt: await f.lastModified(),
      ));
    }
    result.sort((a, b) => b.path.compareTo(a.path));
    return result;
  }

  /// Guarda una firma nueva; conserva como máximo [maxSaved].
  Future<SavedSignature> save(Uint8List png) async {
    final info = img.PngDecoder().startDecode(png);
    if (info == null) throw const FileStorageException('La firma no es un PNG válido');
    final dir = await _storage.appDirectory(directoryName);
    final now = _clock();
    // Marca de tiempo con ancho fijo: el orden alfabético es el cronológico.
    final name = 'signature_${now.microsecondsSinceEpoch.toString().padLeft(17, '0')}.png';
    final file = File(p.join(dir.path, name));
    try {
      await file.writeAsBytes(png, flush: true);
    } on FileSystemException catch (e) {
      throw FileStorageException('No se pudo guardar la firma', e);
    }
    final all = await list();
    for (final old in all.skip(maxSaved)) {
      await delete(old);
    }
    return SavedSignature(path: file.path, width: info.width, height: info.height, createdAt: now);
  }

  Future<void> delete(SavedSignature signature) async {
    final file = File(signature.path);
    if (await file.exists()) await file.delete();
  }
}
