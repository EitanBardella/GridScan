import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/failures.dart';
import 'package:gridscan/core/errors/result.dart';
import 'package:gridscan/data/repositories/document_repository_impl.dart';
import 'package:gridscan/data/repositories/folder_repository_impl.dart';
import 'package:gridscan/domain/domain.dart';

import '../helpers/test_env.dart';

void main() {
  late TestEnv env;
  late DocumentRepositoryImpl repo;

  setUp(() async {
    env = await TestEnv.create();
    repo = DocumentRepositoryImpl(
      database: env.database,
      storage: env.storage,
      clock: env.clock,
    );
  });

  /// Lee las columnas desnormalizadas directamente de SQLite.
  Future<(int, int)> storedStats(String id) async {
    final db = await env.database.database;
    final row = (await db.query(
      'documents',
      columns: ['page_count', 'total_size_bytes'],
      where: 'id = ?',
      whereArgs: [id],
    ))
        .single;
    return (row['page_count']! as int, row['total_size_bytes']! as int);
  }

  Future<DocumentProject> saveWithPages(String id, int count, {String? title}) async {
    final pages = [
      for (var i = 0; i < count; i++) await env.makePage(id, '$id-p$i', order: i),
    ];
    return expectSuccess(
      await repo.saveDocument(env.makeDocument(id, title: title ?? id, pages: pages)),
    );
  }

  int sumPages(DocumentProject d) =>
      d.pages.fold(0, (s, p) => s + p.fileSizeBytes);

  group('saveDocument', () {
    test('persiste páginas con tamaño real en disco y recalcula estadísticas', () async {
      final doc = await saveWithPages('d1', 3);

      expect(doc.pageCount, 3);
      expect(doc.pages.map((p) => p.order), [0, 1, 2]);
      for (final page in doc.pages) {
        expect(
          page.fileSizeBytes,
          await diskSize([page.originalImagePath, page.thumbnailPath]),
        );
      }
      expect(doc.totalSizeBytes, await env.storage.documentSize('d1'));
      expect(await storedStats('d1'), (3, doc.totalSizeBytes));
    });

    test('actualizar quitando una página borra sus archivos y recalcula', () async {
      final doc = await saveWithPages('d1', 3);
      final removed = doc.pages[1];

      final updated = expectSuccess(
        await repo.saveDocument(
          doc.copyWith(title: 'Nuevo', pages: [doc.pages[2], doc.pages[0]]),
        ),
      );

      expect(updated.title, 'Nuevo');
      expect(updated.pages.map((p) => p.id), [doc.pages[2].id, doc.pages[0].id]);
      expect(updated.pages.map((p) => p.order), [0, 1]);
      expect(await File(removed.originalImagePath).exists(), isFalse);
      expect(await storedStats('d1'), (2, sumPages(updated)));
      expect(updated.updatedAt.isAfter(doc.updatedAt), isTrue);
    });

    test('título vacío → ValidationFailure', () async {
      final result = await repo.saveDocument(env.makeDocument('d1', title: '   '));
      expect(result.failureOrNull, isA<ValidationFailure>());
    });

    test('carpeta inexistente → NotFoundFailure', () async {
      final result = await repo.saveDocument(
        env.makeDocument('d1', folderId: 'no-existe'),
      );
      expect(result.failureOrNull, isA<NotFoundFailure>());
    });
  });

  group('páginas', () {
    test('addPage inserta en la posición pedida y desplaza el resto', () async {
      final doc = await saveWithPages('d1', 2);
      final before = sumPages(doc);
      final newPage = await env.makePage('d1', 'nueva', order: 0);

      final stored = expectSuccess(await repo.addPage('d1', newPage));
      expect(stored.order, 0);
      expect(stored.fileSizeBytes, greaterThan(0));

      final reloaded = expectSuccess(await repo.getDocumentById('d1'));
      expect(reloaded.pages.map((p) => p.id), ['nueva', 'd1-p0', 'd1-p1']);
      expect(reloaded.pages.map((p) => p.order), [0, 1, 2]);
      expect(await storedStats('d1'), (3, before + stored.fileSizeBytes));
    });

    test('addPage con orden fuera de rango la añade al final', () async {
      await saveWithPages('d1', 2);
      final stored = expectSuccess(
        await repo.addPage('d1', await env.makePage('d1', 'x', order: 99)),
      );
      expect(stored.order, 2);
    });

    test('addPage en documento inexistente → NotFoundFailure', () async {
      final page = await env.makePage('zz', 'p');
      expect((await repo.addPage('zz', page)).failureOrNull, isA<NotFoundFailure>());
    });

    test('updatePage recalcula tamaño y borra la imagen procesada reemplazada', () async {
      final doc = await saveWithPages('d1', 2);
      final page = doc.pages.first;

      final firstProcessed = await env.storage.saveProcessedImage(
        documentId: 'd1',
        pageId: page.id,
        bytes: jpeg(300, 300),
      );
      final v1 = expectSuccess(
        await repo.updatePage(
          page.copyWith(
            processedImagePath: firstProcessed,
            filter: ScanFilterType.blackAndWhite,
            order: 7, // se ignora: el orden solo cambia con reorderPages
          ),
        ),
      );
      expect(v1.order, 0);
      expect(v1.filter, ScanFilterType.blackAndWhite);
      expect(v1.fileSizeBytes, page.fileSizeBytes + await File(firstProcessed).length());

      // Nueva versión procesada en otra ruta: la anterior debe borrarse.
      final replacement = '${env.root.path}/documents/d1/pages/${page.id}_v2.jpg';
      await File(replacement).writeAsBytes(jpeg(600, 600));
      final v2 = expectSuccess(
        await repo.updatePage(v1.copyWith(processedImagePath: replacement)),
      );
      expect(await File(firstProcessed).exists(), isFalse);
      expect(await File(page.originalImagePath).exists(), isTrue);

      final reloaded = expectSuccess(await repo.getDocumentById('d1'));
      expect(await storedStats('d1'), (2, sumPages(reloaded)));
      expect(reloaded.pages.first.fileSizeBytes, v2.fileSizeBytes);
    });

    test('deletePage normaliza el orden, borra archivos y recalcula', () async {
      final doc = await saveWithPages('d1', 3);
      final victim = doc.pages[1];

      expectSuccess(await repo.deletePage(victim.id));

      final reloaded = expectSuccess(await repo.getDocumentById('d1'));
      expect(reloaded.pages.map((p) => p.id), ['d1-p0', 'd1-p2']);
      expect(reloaded.pages.map((p) => p.order), [0, 1]);
      expect(await File(victim.originalImagePath).exists(), isFalse);
      expect(await File(victim.thumbnailPath!).exists(), isFalse);
      expect(await storedStats('d1'), (2, sumPages(reloaded)));
      expect(await storedStats('d1'), (2, await env.storage.documentSize('d1')));
    });

    test('deletePage inexistente → NotFoundFailure', () async {
      expect((await repo.deletePage('nada')).failureOrNull, isA<NotFoundFailure>());
    });

    test('reorderPages aplica el nuevo orden', () async {
      await saveWithPages('d1', 3);
      final pages = expectSuccess(
        await repo.reorderPages('d1', ['d1-p2', 'd1-p0', 'd1-p1']),
      );
      expect(pages.map((p) => p.id), ['d1-p2', 'd1-p0', 'd1-p1']);
      expect(pages.map((p) => p.order), [0, 1, 2]);
      expect((await storedStats('d1')).$1, 3);
    });

    test('reorderPages con ids incompletos, duplicados o ajenos → ValidationFailure', () async {
      await saveWithPages('d1', 3);
      for (final ids in [
        ['d1-p0', 'd1-p1'],
        ['d1-p0', 'd1-p0', 'd1-p1'],
        ['d1-p0', 'd1-p1', 'otro'],
      ]) {
        expect(
          (await repo.reorderPages('d1', ids)).failureOrNull,
          isA<ValidationFailure>(),
          reason: '$ids',
        );
      }
      // El orden original sigue intacto.
      final doc = expectSuccess(await repo.getDocumentById('d1'));
      expect(doc.pages.map((p) => p.id), ['d1-p0', 'd1-p1', 'd1-p2']);
    });
  });

  group('consultas', () {
    test('getDocumentById inexistente → NotFoundFailure', () async {
      expect(
        (await repo.getDocumentById('nada')).failureOrNull,
        isA<NotFoundFailure>(),
      );
    });

    test('recientes por fecha de modificación y orden por nombre', () async {
      await saveWithPages('a', 1, title: 'Banco');
      await saveWithPages('b', 1, title: 'apuntes');
      await saveWithPages('c', 1, title: 'Contrato');

      final recent = expectSuccess(await repo.getRecentDocuments(limit: 2));
      expect(recent.map((d) => d.id), ['c', 'b']);

      final byName = expectSuccess(
        await repo.getDocuments(sort: DocumentSort.nameAsc),
      );
      expect(byName.map((d) => d.title), ['apuntes', 'Banco', 'Contrato']);
    });

    test('filtra por carpeta y sin clasificar', () async {
      final folders = FolderRepositoryImpl(database: env.database, storage: env.storage);
      final folder = expectSuccess(await folders.createFolder(name: 'Facturas'));
      expectSuccess(await repo.saveDocument(env.makeDocument('in', folderId: folder.id)));
      expectSuccess(await repo.saveDocument(env.makeDocument('out')));

      final inFolder = expectSuccess(await repo.getDocuments(folderId: folder.id));
      final unfiled = expectSuccess(await repo.getDocuments(onlyUnfiled: true));
      expect(inFolder.map((d) => d.id), ['in']);
      expect(unfiled.map((d) => d.id), ['out']);
    });

    test('busca por título y por texto OCR sin distinguir mayúsculas', () async {
      final page = await env.makePage('ocr', 'p0', ocr: 'Importe TOTAL: 64,18 EUR');
      expectSuccess(
        await repo.saveDocument(env.makeDocument('ocr', title: 'Factura', pages: [page])),
      );
      await saveWithPages('t', 1, title: 'Contrato de Alquiler');

      Future<List<String>> search(String q) async =>
          expectSuccess(await repo.searchDocuments(q)).map((d) => d.id).toList();

      expect(await search('total'), ['ocr']);
      expect(await search('alquiler'), ['t']);
      expect(await search('  '), isEmpty);
      expect(await search('%'), isEmpty, reason: 'los comodines se escapan');
    });
  });

  test('deleteDocument elimina filas en cascada y su carpeta en disco', () async {
    await saveWithPages('d1', 2);
    expectSuccess(await repo.deleteDocument('d1'));

    final db = await env.database.database;
    expect(await db.query('pages', where: 'document_id = ?', whereArgs: ['d1']), isEmpty);
    expect(await env.storage.documentSize('d1'), 0);
    expect((await repo.deleteDocument('d1')).failureOrNull, isA<NotFoundFailure>());
  });

  test('rename y move actualizan y validan', () async {
    await saveWithPages('d1', 1);
    final renamed = expectSuccess(await repo.renameDocument('d1', '  Nuevo  '));
    expect(renamed.title, 'Nuevo');
    expect((await repo.renameDocument('d1', '')).failureOrNull, isA<ValidationFailure>());
    expect(
      (await repo.moveDocument('d1', 'no-existe')).failureOrNull,
      isA<NotFoundFailure>(),
    );
    expect(
      (await repo.renameDocument('nada', 'x')),
      isA<Failed<DocumentProject>>(),
    );
  });
}
