import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:gridscan/data/datasources/file_storage_service.dart';
import 'package:gridscan/data/datasources/local_database_service.dart';
import 'package:gridscan/data/repositories/document_repository_impl.dart';
import 'package:gridscan/data/services/backup_service.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_env.dart';

void main() {
  late TestEnv env;
  late DocumentRepositoryImpl repo;
  late BackupService backup;

  setUp(() async {
    env = await TestEnv.create();
    repo = DocumentRepositoryImpl(database: env.database, storage: env.storage, clock: env.clock);
    backup = BackupService(database: env.database, storage: env.storage);
  });

  Future<DocumentProject> seed(String id, {String title = 'Contrato', String? ocr}) async {
    final pages = [
      await env.makePage(id, '$id-p0', ocr: ocr),
      await env.makePage(id, '$id-p1', order: 1),
    ];
    return expectSuccess(await repo.saveDocument(env.makeDocument(id, title: title, pages: pages)));
  }

  Future<String> zipPath() async => p.join((await Directory.systemTemp.createTemp('gridscan_zip_')).path, 'r.zip');

  test('el .zip contiene manifiesto, base de datos y la carpeta documents/', () async {
    await seed('d1');
    final summary = await backup.export(outputPath: await zipPath());

    final archive = ZipDecoder().decodeBytes(await File(summary.path).readAsBytes());
    final names = archive.files.map((f) => f.name).toList();
    expect(names, containsAll([BackupService.manifestName, BackupService.databaseEntry]));
    expect(names.where((n) => n.startsWith('documents/d1/pages/')), hasLength(2));
    expect(names.where((n) => n.startsWith('documents/d1/thumbnails/')), hasLength(2));
    expect(summary.files, 4);
    // La conexión se reabre sola tras el respaldo.
    expect(expectSuccess(await repo.getDocuments()), hasLength(1));
  });

  test('restaurar devuelve la biblioteca al estado del respaldo', () async {
    final original = await seed('d1', ocr: 'Factura 42');
    final summary = await backup.export(outputPath: await zipPath());

    // Cambios posteriores: un documento nuevo y el original borrado.
    await seed('d2', title: 'Posterior');
    expectSuccess(await repo.deleteDocument('d1'));
    expect(File(original.pages.first.originalImagePath).existsSync(), isFalse);

    await backup.restore(summary.path);
    final docs = expectSuccess(await repo.getDocuments());
    expect(docs.map((d) => d.id), ['d1']);
    final restored = expectSuccess(await repo.getDocumentById('d1'));
    expect(restored.pages, hasLength(2));
    expect(restored.pages.first.ocrText, 'Factura 42');
    for (final page in restored.pages) {
      expect(File(page.originalImagePath).existsSync(), isTrue, reason: page.originalImagePath);
    }
    expect(Directory(p.join(env.root.path, 'documents', 'd2')).existsSync(), isFalse);
  });

  test('en otro dispositivo las rutas se trasladan a la nueva raíz', () async {
    await seed('d1');
    final summary = await backup.export(outputPath: await zipPath());

    // "Otro teléfono": raíz y base de datos vacías en otro directorio.
    final other = await Directory.systemTemp.createTemp('gridscan_other_');
    addTearDown(() => other.delete(recursive: true));
    final db = LocalDatabaseService(factory: databaseFactoryFfi, path: p.join(other.path, 'other.db'));
    addTearDown(db.close);
    final storage = FileStorageService(rootDirectory: () async => other);
    await db.database; // instalación nueva
    await BackupService(database: db, storage: storage).restore(summary.path);

    final otherRepo = DocumentRepositoryImpl(database: db, storage: storage);
    final doc = expectSuccess(await otherRepo.getDocumentById('d1'));
    for (final page in doc.pages) {
      expect(p.isWithin(other.path, page.originalImagePath), isTrue, reason: page.originalImagePath);
      expect(File(page.originalImagePath).existsSync(), isTrue);
      expect(File(page.thumbnailPath!).existsSync(), isTrue);
    }
  });

  test('un .zip ajeno se rechaza sin tocar la biblioteca', () async {
    await seed('d1');
    final path = await zipPath();
    final zip = ZipFileEncoder()..create(path);
    zip.addArchiveFile(ArchiveFile.string('hola.txt', 'no soy un respaldo'));
    await zip.close();

    await expectLater(backup.restore(path), throwsA(isA<ValidationException>()));
    expect(expectSuccess(await repo.getDocuments()), hasLength(1));
  });

  test('entradas fuera de documents/ (path traversal) se rechazan', () async {
    await seed('d1');
    final good = await backup.export(outputPath: await zipPath());
    final archive = ZipDecoder().decodeBytes(await File(good.path).readAsBytes());
    final path = await zipPath();
    final zip = ZipFileEncoder()..create(path);
    for (final f in archive.files) {
      zip.addArchiveFile(ArchiveFile.bytes(f.name, f.content));
    }
    zip.addArchiveFile(ArchiveFile.string('documents/../../evil.txt', 'x'));
    await zip.close();

    await expectLater(backup.restore(path), throwsA(isA<ValidationException>()));
    expect(File(p.join(env.root.parent.path, 'evil.txt')).existsSync(), isFalse);
    expect(expectSuccess(await repo.getDocuments()), hasLength(1));
  });

  test('relocatePath localiza documents/ aunque cambie la raíz', () {
    expect(
      BackupService.relocatePath('/data/user/0/app/app_flutter/documents/d1/pages/a.jpg',
          oldRoot: '/data/user/0/app/app_flutter', newRoot: p.join('x', 'root')),
      p.join('x', 'root', 'documents', 'd1', 'pages', 'a.jpg'),
    );
    expect(
      BackupService.relocatePath('/var/mobile/UUID/Documents/documents/d1/a.jpg', oldRoot: null, newRoot: 'r'),
      p.join('r', 'documents', 'd1', 'a.jpg'),
    );
    expect(BackupService.relocatePath('/otra/ruta.jpg', oldRoot: '/data', newRoot: 'r'), '/otra/ruta.jpg');
  });
}
