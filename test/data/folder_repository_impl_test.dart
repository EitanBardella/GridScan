import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/failures.dart';
import 'package:gridscan/data/repositories/document_repository_impl.dart';
import 'package:gridscan/data/repositories/folder_repository_impl.dart';
import 'package:gridscan/domain/domain.dart';

import '../helpers/test_env.dart';

void main() {
  late TestEnv env;
  late FolderRepositoryImpl folders;
  late DocumentRepositoryImpl documents;

  setUp(() async {
    env = await TestEnv.create();
    folders = FolderRepositoryImpl(
      database: env.database,
      storage: env.storage,
      clock: env.clock,
    );
    documents = DocumentRepositoryImpl(
      database: env.database,
      storage: env.storage,
      clock: env.clock,
    );
  });

  Future<DocumentFolder> create(String name, {String? parentId}) async =>
      expectSuccess(await folders.createFolder(name: name, parentId: parentId));

  Future<DocumentProject> docIn(String id, String? folderId) async {
    final page = await env.makePage(id, '$id-p0');
    return expectSuccess(
      await documents.saveDocument(
        env.makeDocument(id, folderId: folderId, pages: [page]),
      ),
    );
  }

  test('crea carpetas y devuelve estadísticas de sus documentos', () async {
    final facturas = expectSuccess(
      await folders.createFolder(
        name: ' Facturas ',
        icon: FolderIcon.receipt,
        colorValue: 0xFF2563EB,
      ),
    );
    expect(facturas.name, 'Facturas');
    expect(facturas.icon, FolderIcon.receipt);
    expect(facturas.documentCount, 0);

    final a = await docIn('a', facturas.id);
    final b = await docIn('b', facturas.id);

    final reloaded = expectSuccess(await folders.getFolderById(facturas.id));
    expect(reloaded.documentCount, 2);
    expect(reloaded.totalSizeBytes, a.totalSizeBytes + b.totalSizeBytes);
    expect(reloaded.colorValue, 0xFF2563EB);
  });

  test('lista por padre ordenado por nombre', () async {
    final root = await create('Universidad');
    await create('trámites');
    await create('Biología', parentId: root.id);
    await create('Arte', parentId: root.id);

    final top = expectSuccess(await folders.getFolders());
    final children = expectSuccess(await folders.getFolders(parentId: root.id));
    expect(top.map((f) => f.name), ['trámites', 'Universidad']);
    expect(children.map((f) => f.name), ['Arte', 'Biología']);
  });

  test('validaciones: nombre vacío, padre inexistente, ciclos', () async {
    expect(
      (await folders.createFolder(name: '  ')).failureOrNull,
      isA<ValidationFailure>(),
    );
    expect(
      (await folders.createFolder(name: 'x', parentId: 'nada')).failureOrNull,
      isA<NotFoundFailure>(),
    );

    final parent = await create('Padre');
    final child = await create('Hijo', parentId: parent.id);
    expect(
      (await folders.updateFolder(parent.copyWith(parentId: child.id))).failureOrNull,
      isA<ValidationFailure>(),
    );
    expect(
      (await folders.updateFolder(parent.copyWith(parentId: parent.id))).failureOrNull,
      isA<ValidationFailure>(),
    );
  });

  test('updateFolder renombra y mueve', () async {
    final a = await create('A');
    final b = await create('B');
    final updated = expectSuccess(
      await folders.updateFolder(b.copyWith(name: 'B2', parentId: a.id)),
    );
    expect(updated.name, 'B2');
    expect(updated.parentId, a.id);
    expect(updated.updatedAt.isAfter(b.updatedAt), isTrue);
    expect(
      (await folders.updateFolder(b.copyWith(id: 'nada'))).failureOrNull,
      isA<NotFoundFailure>(),
    );
  });

  test('borrar sin contenido deja los documentos sin clasificar', () async {
    final parent = await create('Padre');
    final child = await create('Hijo', parentId: parent.id);
    await docIn('d1', parent.id);
    await docIn('d2', child.id);

    expectSuccess(await folders.deleteFolder(parent.id));

    expect(expectSuccess(await folders.getFolders()), isEmpty);
    expect((await folders.getFolderById(child.id)).failureOrNull, isA<NotFoundFailure>());
    final unfiled = expectSuccess(await documents.getDocuments(onlyUnfiled: true));
    expect(unfiled.map((d) => d.id).toSet(), {'d1', 'd2'});
    expect(await env.storage.documentSize('d1'), greaterThan(0));
  });

  test('borrar con contenido elimina documentos, páginas y archivos', () async {
    final parent = await create('Padre');
    final child = await create('Hijo', parentId: parent.id);
    await docIn('d1', parent.id);
    await docIn('d2', child.id);
    await docIn('fuera', null);

    expectSuccess(await folders.deleteFolder(parent.id, deleteContents: true));

    final remaining = expectSuccess(await documents.getDocuments());
    expect(remaining.map((d) => d.id), ['fuera']);
    expect(await env.storage.documentSize('d1'), 0);
    expect(await env.storage.documentSize('d2'), 0);
    final db = await env.database.database;
    expect((await db.query('pages')).length, 1);
  });

  test('borrar carpeta inexistente → NotFoundFailure', () async {
    expect((await folders.deleteFolder('nada')).failureOrNull, isA<NotFoundFailure>());
  });
}
