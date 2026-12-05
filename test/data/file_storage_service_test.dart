import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async => env = await TestEnv.create());

  test('crea una carpeta aislada por documento con pages/ y thumbnails/', () async {
    final a = await env.storage.documentDirectory('doc-a');
    final b = await env.storage.documentDirectory('doc-b');

    expect(a.path, isNot(b.path));
    expect(p.isWithin(env.root.path, a.path), isTrue);
    expect(await Directory(p.join(a.path, 'pages')).exists(), isTrue);
    expect(await Directory(p.join(a.path, 'thumbnails')).exists(), isTrue);
  });

  test('guarda original y procesada y calcula tamaños', () async {
    final original = await env.storage.saveOriginalImage(
      documentId: 'doc',
      pageId: 'p1',
      bytes: jpeg(400, 500),
    );
    final processed = await env.storage.saveProcessedImage(
      documentId: 'doc',
      pageId: 'p1',
      bytes: jpeg(300, 300),
    );

    expect(p.basename(original), 'p1_original.jpg');
    expect(p.basename(processed), 'p1_processed.jpg');

    final expected = await diskSize([original, processed]);
    expect(await env.storage.filesSize([original, processed, original, null]), expected);
    expect(await env.storage.documentSize('doc'), expected);
    expect(await env.storage.fileSize('/no/existe.jpg'), 0);
  });

  test('importa una imagen existente conservando la extensión', () async {
    final source = File(p.join(env.root.path, 'camara.PNG'));
    await source.writeAsBytes(img.encodePng(img.Image(width: 10, height: 10)));

    final path = await env.storage.importOriginalImage(
      documentId: 'doc',
      pageId: 'p1',
      sourcePath: source.path,
    );
    expect(p.basename(path), 'p1_original.png');
    expect(await File(path).length(), await source.length());
  });

  test('genera miniaturas livianas que conservan la proporción', () async {
    final original = await env.storage.saveOriginalImage(
      documentId: 'doc',
      pageId: 'p1',
      bytes: jpeg(1600, 2000),
    );
    final thumb = await env.storage.generateThumbnail(
      documentId: 'doc',
      pageId: 'p1',
      sourcePath: original,
    );

    final decoded = img.decodeJpg(await File(thumb).readAsBytes())!;
    expect(decoded.width, 320);
    expect(decoded.height, 400);
    expect(await File(thumb).length(), lessThan(await File(original).length()));
  });

  test('no amplía imágenes menores que el ancho máximo', () async {
    final original = await env.storage.saveOriginalImage(
      documentId: 'doc',
      pageId: 'p1',
      bytes: jpeg(200, 100),
    );
    final thumb = await env.storage.generateThumbnail(
      documentId: 'doc',
      pageId: 'p1',
      sourcePath: original,
    );
    expect(img.decodeJpg(await File(thumb).readAsBytes())!.width, 200);
  });

  test('miniatura de un archivo que no es imagen → FileStorageException', () async {
    final bogus = File(p.join(env.root.path, 'bogus.jpg'));
    await bogus.writeAsString('no soy una imagen');
    expect(
      () => env.storage.generateThumbnail(
        documentId: 'doc',
        pageId: 'p1',
        sourcePath: bogus.path,
      ),
      throwsA(isA<FileStorageException>()),
    );
  });

  test('rechaza ids con separadores de ruta', () {
    expect(
      () => env.storage.documentDirectory('../fuera'),
      throwsA(isA<FileStorageException>()),
    );
    expect(
      () => env.storage.saveOriginalImage(
        documentId: 'doc',
        pageId: r'..\x',
        bytes: jpeg(10, 10),
      ),
      throwsA(isA<FileStorageException>()),
    );
  });

  test('elimina la carpeta completa de un documento', () async {
    await env.makePage('doc', 'p1');
    final size = await env.storage.documentSize('doc');

    expect(await env.storage.deleteDocumentDirectory('doc'), size);
    expect(await env.storage.documentSize('doc'), 0);
    expect(await env.storage.deleteDocumentDirectory('doc'), 0);
  });

  test('elimina carpetas y archivos huérfanos sin tocar lo referenciado', () async {
    final kept = await env.makePage('doc-ok', 'p1');
    final orphanInValidDoc = await env.storage.saveProcessedImage(
      documentId: 'doc-ok',
      pageId: 'p1',
      bytes: jpeg(50, 50),
    );
    await env.makePage('doc-borrado', 'p9');

    final result = await env.storage.deleteOrphans(
      validDocumentIds: {'doc-ok'},
      referencedPaths: {kept.originalImagePath, kept.thumbnailPath!},
    );

    expect(result.deletedFiles, 3); // procesada huérfana + original y miniatura de doc-borrado
    expect(result.freedBytes, greaterThan(0));
    expect(await File(kept.originalImagePath).exists(), isTrue);
    expect(await File(kept.thumbnailPath!).exists(), isTrue);
    expect(await File(orphanInValidDoc).exists(), isFalse);
    expect(await env.storage.documentSize('doc-borrado'), 0);
  });
}
