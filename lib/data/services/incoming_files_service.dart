import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Tipo de archivo recibido desde otra app.
enum IncomingKind { pdf, image, other }

/// Archivo recibido por "Abrir con" / "Compartir" (ya copiado a la caché).
class IncomingFile {
  const IncomingFile({required this.path, required this.name, required this.kind});

  final String path;
  final String name;
  final IncomingKind kind;

  static IncomingFile? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final path = raw['path'], name = raw['name'], kind = raw['kind'];
    if (path is! String || path.isEmpty) return null;
    return IncomingFile(
      path: path,
      name: name is String && name.isNotEmpty ? name : path.split(Platform.pathSeparator).last,
      kind: switch (kind) {
        'pdf' => IncomingKind.pdf,
        'image' => IncomingKind.image,
        _ => IncomingKind.other,
      },
    );
  }

  @override
  String toString() => 'IncomingFile($name, $kind)';
}

/// Puerto hacia la plataforma (inyectable en tests).
abstract interface class IncomingFilesSource {
  /// Archivos con los que se abrió la app (solo la primera vez).
  Future<List<IncomingFile>> initialFiles();

  /// Archivos recibidos con la app ya abierta.
  Stream<List<IncomingFile>> get updates;
}

/// `MethodChannel` implementado en `MainActivity.kt` (Android). En otras
/// plataformas no llega nada.
class MethodChannelIncomingFiles implements IncomingFilesSource {
  MethodChannelIncomingFiles([MethodChannel? channel])
      : _channel = channel ?? const MethodChannel('gridscan/incoming_files') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFiles') _updates.add(_parse(call.arguments));
    });
  }

  final MethodChannel _channel;
  final _updates = StreamController<List<IncomingFile>>.broadcast();

  static bool get supported => !kIsWeb && Platform.isAndroid;

  @override
  Future<List<IncomingFile>> initialFiles() async {
    if (!supported) return const [];
    try {
      return _parse(await _channel.invokeMethod<List<Object?>>('getInitialFiles'));
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      debugPrint('[incoming] $e');
      return const [];
    }
  }

  @override
  Stream<List<IncomingFile>> get updates => _updates.stream;

  static List<IncomingFile> _parse(Object? raw) => [
        if (raw is List)
          for (final item in raw) ?IncomingFile.fromMap(item),
      ];
}

/// Sin plataforma (tests).
class NoIncomingFiles implements IncomingFilesSource {
  const NoIncomingFiles();

  @override
  Future<List<IncomingFile>> initialFiles() async => const [];

  @override
  Stream<List<IncomingFile>> get updates => const Stream.empty();
}
