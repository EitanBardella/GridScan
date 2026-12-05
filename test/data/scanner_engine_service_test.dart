import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:gridscan/data/services/scanner_engine_service.dart';
import 'package:image/image.dart' as img;

class FakeNativeScanner implements NativeDocumentScanner {
  FakeNativeScanner(this.result, {this.error});
  final List<String>? result;
  final Object? error;
  int? lastMaxPages;

  @override
  Future<List<String>?> scan({required int maxPages}) async {
    lastMaxPages = maxPages;
    if (error != null) throw error!;
    return result;
  }
}

class FakeGallery implements GalleryImagePicker {
  FakeGallery(this.paths);
  final List<String> paths;

  @override
  Future<List<String>> pickImages({int? limit}) async => paths;
}

class FakeCamera implements SystemCamera {
  FakeCamera(this.path);
  final String? path;
  int calls = 0;

  @override
  Future<String?> takePhoto() async {
    calls++;
    return path;
  }
}

void main() {
  test('sin escáner nativo genera una página sintética por captura', () async {
    final engine = ScannerEngineService(seed: () => 7);
    expect(engine.hasNativeScanner, isFalse);

    final frames = await engine.scan(const ScanRequest(maxPages: 20));
    expect(frames, hasLength(1));
    final page = img.decodeJpg(await frames.single.read())!;
    expect(page.height, greaterThan(page.width));

    final card = img.decodeJpg(await (await engine.scan(const ScanRequest(maxPages: 2, isIdCard: true))).single.read())!;
    expect(card.width, greaterThan(card.height), reason: 'tarjeta apaisada');
  });

  test('con escáner nativo devuelve sus archivos y respeta el límite de páginas', () async {
    final native = FakeNativeScanner(['/tmp/a.jpg', '/tmp/b.jpg']);
    final engine = ScannerEngineService(nativeScanner: native);

    final frames = await engine.scan(const ScanRequest(maxPages: 2));
    expect(native.lastMaxPages, 2);
    expect(frames.map((f) => f.path), ['/tmp/a.jpg', '/tmp/b.jpg']);
  });

  test('cancelar el escáner devuelve una lista vacía', () async {
    final engine = ScannerEngineService(nativeScanner: FakeNativeScanner(null));
    expect(await engine.scan(const ScanRequest(maxPages: 5)), isEmpty);
  });

  test('permiso denegado → PermissionDeniedException; otros errores → ScannerException', () async {
    final denied = ScannerEngineService(
      nativeScanner: FakeNativeScanner(
        null,
        error: const CunningDocumentScannerException('no', code: 'permission_denied'),
      ),
    );
    await expectLater(denied.scan(const ScanRequest(maxPages: 1)), throwsA(isA<PermissionDeniedException>()));

    final broken = ScannerEngineService(
      nativeScanner: FakeNativeScanner(null, error: const CunningDocumentScannerException('boom', code: 'x')),
    );
    await expectLater(broken.scan(const ScanRequest(maxPages: 1)), throwsA(isA<ScannerException>()));
  });

  test('si ML Kit falla usa la cámara del sistema y guarda el detalle técnico', () async {
    final camera = FakeCamera('/tmp/foto.jpg');
    final engine = ScannerEngineService(
      nativeScanner: FakeNativeScanner(null, error: const CunningDocumentScannerException('module missing', code: 'ERROR')),
      systemCamera: camera,
    );
    final frames = await engine.scan(const ScanRequest(maxPages: 20));
    expect(camera.calls, 1);
    expect(frames.single.path, '/tmp/foto.jpg');
    expect(frames.single.fromScanner, isFalse, reason: 'pasa por el filtro de la app');
    expect(engine.lastScannerError, contains('module missing'));

    // Permiso denegado no se esconde tras el respaldo.
    final denied = ScannerEngineService(
      nativeScanner: FakeNativeScanner(null, error: const CunningDocumentScannerException('no', code: 'permission_denied')),
      systemCamera: camera,
    );
    await expectLater(denied.scan(const ScanRequest(maxPages: 1)), throwsA(isA<PermissionDeniedException>()));
    expect(camera.calls, 1);
  });

  test('el mensaje de error incluye el código y el detalle del plugin', () async {
    final broken = ScannerEngineService(
      nativeScanner: FakeNativeScanner(null, error: const CunningDocumentScannerException('boom', code: 'ERROR')),
    );
    await expectLater(
      broken.scan(const ScanRequest(maxPages: 1)),
      throwsA(isA<ScannerException>().having((e) => e.message, 'message', contains('ERROR: boom'))),
    );
  });

  test('galería: selección múltiple real o simulada', () async {
    final dir = await Directory.systemTemp.createTemp('gallery_');
    addTearDown(() => dir.delete(recursive: true));
    final files = [
      for (var i = 0; i < 3; i++)
        (File('${dir.path}/$i.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 10, height: 10)))).path,
    ];

    final real = ScannerEngineService(gallery: FakeGallery(files));
    final picked = await real.importFromGallery();
    expect(picked.map((f) => f.path), files);
    expect(await picked.first.read(), isNotEmpty);

    expect(await ScannerEngineService().importFromGallery(), hasLength(1));
  });

  test('recortar sin recortador nativo → ScannerException', () async {
    await expectLater(ScannerEngineService().cropManually('/x.jpg'), throwsA(isA<ScannerException>()));
  });
}
