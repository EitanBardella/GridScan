import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/data/repositories/document_repository_impl.dart';
import 'package:gridscan/data/services/image_filter_service.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:image/image.dart' as img;

import '../helpers/test_env.dart';

void main() {
  late TestEnv env;
  late ImageFilterService filters;
  late DocumentRepositoryImpl repo;

  setUp(() async {
    env = await TestEnv.create();
    filters = ImageFilterService(storage: env.storage);
    repo = DocumentRepositoryImpl(database: env.database, storage: env.storage);
  });

  /// Página de 300×400 guardada en disco y persistida en BD.
  Future<ScannedPage> storedPage() async {
    final page = await env.makePage('doc', 'p1', width: 300, height: 400, withThumbnail: false);
    final doc = expectSuccess(await repo.saveDocument(env.makeDocument('doc', pages: [page])));
    return doc.pages.single;
  }

  (int, int) dims(String path) {
    final i = img.decodeImage(File(path).readAsBytesSync())!;
    return (i.width, i.height);
  }

  test('aplicar filtros nunca modifica el original', () async {
    final page = await storedPage();
    final before = await File(page.originalImagePath).readAsBytes();

    var current = page;
    for (final f in [ScanFilterType.magicColor, ScanFilterType.blackAndWhite, ScanFilterType.grayscale]) {
      current = await filters.render(current, filter: f);
      expect(current.filter, f);
      expect(File(current.processedImagePath!).existsSync(), isTrue);
    }
    expect(await File(page.originalImagePath).readAsBytes(), before);
  });

  test('cada render usa archivos nuevos y el repositorio borra los anteriores', () async {
    final page = await storedPage();
    final v1 = expectSuccess(await repo.updatePage(await filters.render(page, filter: ScanFilterType.magicColor)));
    final v2 = expectSuccess(await repo.updatePage(await filters.render(v1, filter: ScanFilterType.grayscale)));

    expect(v2.processedImagePath, isNot(v1.processedImagePath));
    expect(v2.thumbnailPath, isNot(v1.thumbnailPath));
    expect(File(v1.processedImagePath!).existsSync(), isFalse);
    expect(File(v1.thumbnailPath!).existsSync(), isFalse);
    expect(File(v2.processedImagePath!).existsSync(), isTrue);
    expect(v2.fileSizeBytes, await diskSize(v2.filePaths));
  });

  test('"original" sin rotar no duplica la imagen', () async {
    final page = await storedPage();
    final filtered = await filters.render(page, filter: ScanFilterType.magicColor);
    final back = await filters.render(filtered, filter: ScanFilterType.original);

    expect(back.processedImagePath, isNull);
    expect(back.displayImagePath, page.originalImagePath);
    expect(File(back.thumbnailPath!).existsSync(), isTrue);
  });

  test('rotar acumula cuartos de vuelta y gira la imagen procesada', () async {
    final page = await storedPage();
    final r1 = await filters.rotate(page);
    expect(r1.rotationQuarterTurns, 1);
    expect(dims(r1.processedImagePath!), (400, 300));
    expect((r1.widthPx, r1.heightPx), (400, 300));

    final r2 = await filters.rotate(r1);
    expect(r2.rotationQuarterTurns, 2);
    expect(dims(r2.processedImagePath!), (300, 400));

    final r4 = await filters.rotate(await filters.rotate(r2));
    expect(r4.rotationQuarterTurns, 0);
    expect(r4.filter, page.filter, reason: 'rotar conserva el filtro');
  });

  test('miniatura regenerada tras rotar', () async {
    final page = await storedPage();
    final rotated = await filters.rotate(page);
    final (w, h) = dims(rotated.thumbnailPath!);
    expect(w, greaterThan(h), reason: 'la miniatura refleja la rotación');
  });

  test('recorte manual: nueva fuente, rotación reiniciada y restablecible', () async {
    final page = await filters.rotate(await storedPage());
    // Simula la salida del recortador: un recorte de 120×80.
    final cropFile = File('${env.root.path}/cropper_out.jpg')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: 120, height: 80)));

    final cropSource = await filters.prepareCropSource(page);
    expect(dims(cropSource), (400, 300), reason: 'el recortador ve la página ya rotada');

    final cropped = await filters.applyManualCrop(page, cropFile.path);
    expect(cropped.croppedImagePath, isNotNull);
    expect(cropped.rotationQuarterTurns, 0);
    expect(cropped.sourceImagePath, cropped.croppedImagePath);
    expect(dims(cropped.processedImagePath!), (120, 80));
    expect(File(page.originalImagePath).existsSync(), isTrue);

    final reset = await filters.resetCrop(cropped);
    expect(reset.croppedImagePath, isNull);
    expect(dims(reset.processedImagePath!), (300, 400));
  });

  test('el repositorio contabiliza y borra el recorte', () async {
    final page = await storedPage();
    final cropFile = File('${env.root.path}/c.jpg')
      ..writeAsBytesSync(img.encodeJpg(img.Image(width: 50, height: 50)));
    final cropped = expectSuccess(await repo.updatePage(await filters.applyManualCrop(page, cropFile.path)));
    expect(cropped.fileSizeBytes, await diskSize(cropped.filePaths));

    expectSuccess(await repo.deletePage(cropped.id));
    for (final path in cropped.filePaths) {
      expect(File(path).existsSync(), isFalse, reason: path);
    }
  });
}
