import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/constants/app_constants.dart';
import 'package:gridscan/core/errors/exceptions.dart';
import 'package:gridscan/data/datasources/local_database_service.dart';
import 'package:gridscan/data/repositories/pdf_highlight_repository.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_env.dart';

void main() {
  late TestEnv env;
  late PdfHighlightRepository repo;

  setUp(() async {
    env = await TestEnv.create();
    repo = PdfHighlightRepository(database: env.database);
  });

  test('guarda, ordena, edita la nota y elimina subrayados por PDF', () async {
    final b = await repo.add(pdfKey: 'pdf1', pdfName: 'Libro', pageIndex: 2, start: 5, end: 9, text: 'casa');
    final a = await repo.add(
      pdfKey: 'pdf1', pdfName: 'Libro', pageIndex: 0, start: 30, end: 35, text: 'perro', note: '  importante ');
    final first = await repo.add(pdfKey: 'pdf1', pdfName: 'Libro', pageIndex: 0, start: 2, end: 4, text: 'el');
    await repo.add(pdfKey: 'otro', pdfName: 'Otro', pageIndex: 0, start: 0, end: 3, text: 'abc');

    var list = await repo.forPdf('pdf1');
    expect(list.map((h) => h.id), [first.id, a.id, b.id], reason: 'por página y posición');
    expect(list[1].note, 'importante');
    expect(list[0].hasNote, isFalse);

    await repo.updateNote(first.id, 'nota nueva');
    await repo.updateNote(a.id, '   ');
    list = await repo.forPdf('pdf1');
    expect(list[0].note, 'nota nueva');
    expect(list[1].note, isNull);

    await repo.delete(b.id);
    expect((await repo.forPdf('pdf1')).map((h) => h.id), [first.id, a.id]);
    expect(await repo.forPdf('otro'), hasLength(1));
  });

  test('rechaza selecciones vacías', () async {
    expect(
      repo.add(pdfKey: 'k', pdfName: 'n', pageIndex: 0, start: 4, end: 4, text: ''),
      throwsA(isA<ValidationException>()),
    );
  });

  test('migración v3 → v4 crea la tabla pdf_highlights conservando los datos', () async {
    sqfliteFfiInit();
    final path = p.join(env.root.path, 'v3.db');
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, _) async {
          for (final ddl in LocalDatabaseService.schema) {
            await db.execute(ddl);
          }
        },
      ),
    );
    await legacy.insert('documents', {
      'id': 'd1', 'title': 'Antiguo', 'kind': 'document', 'created_at': 0, 'updated_at': 0,
    });
    final tables = await legacy.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    expect(tables.map((t) => t['name']), isNot(contains(AppConstants.tablePdfHighlights)));
    await legacy.close();

    final service = LocalDatabaseService(factory: databaseFactoryFfi, path: path);
    addTearDown(service.close);
    final db = await service.database;
    expect(await db.getVersion(), 4);
    expect((await db.query('documents')).single['title'], 'Antiguo');

    final migrated = PdfHighlightRepository(database: service);
    await migrated.add(pdfKey: 'k', pdfName: 'n', pageIndex: 1, start: 0, end: 4, text: 'hola');
    expect((await migrated.forPdf('k')).single.text, 'hola');
  });
}
