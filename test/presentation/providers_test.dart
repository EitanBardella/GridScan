import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/failures.dart';
import 'package:gridscan/data/services/settings_store.dart';
import 'package:gridscan/presentation/providers/core_providers.dart';
import 'package:gridscan/presentation/providers/settings_provider.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/providers/folder_providers.dart';

import '../helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async => env = await TestEnv.create());

  ProviderContainer container({required bool seed}) {
    final c = ProviderContainer(
      retry: appProviderRetry,
      overrides: [
        localDatabaseServiceProvider.overrideWithValue(env.database),
        fileStorageServiceProvider.overrideWithValue(env.storage),
        seedDemoDataProvider.overrideWithValue(seed),
        settingsStoreProvider.overrideWithValue(InMemorySettingsStore()),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('con seed activo carga los documentos y carpetas de ejemplo', () async {
    final c = container(seed: true);

    final recent = await c.read(recentDocumentsProvider.future);
    expect(recent.first.title, 'Contrato de Alquiler 2025');
    expect(recent.first.pageCount, 4);
    expect(recent.first.isSigned, isTrue);
    expect(recent.first.coverPath, isNotNull);
    expect(recent.first.totalSizeBytes, greaterThan(0));
    expect(recent.length, 7);

    final folders = await c.read(foldersProvider(null).future);
    expect(folders.map((f) => f.name),
        ['Facturas', 'Personal', 'Trámites', 'Universidad']);
    expect(folders.firstWhere((f) => f.name == 'Personal').documentCount, 2);

    final unfiled = await c.read(
      documentsProvider((
        folderId: null,
        onlyUnfiled: true,
        sort: allDocumentsQuery.sort,
      )).future,
    );
    expect(unfiled.length, 2);

    final ocr = await c.read(documentSearchProvider('importe').future);
    expect(ocr.single.title, 'Factura Electricidad Marzo');

    // El seed solo se aplica sobre una base vacía.
    expect(await c.read(documentActionsProvider).seedDemoData(), isFalse);
  });

  test('sin seed arranca vacío y las acciones refrescan las consultas', () async {
    final c = container(seed: false);
    expect(await c.read(recentDocumentsProvider.future), isEmpty);

    final folder = expectSuccess(
      await c.read(folderActionsProvider).create(name: 'Facturas'),
    );
    final doc = expectSuccess(
      await c.read(documentActionsProvider).save(
            env.makeDocument('d1', title: 'Luz', folderId: folder.id),
          ),
    );

    expect((await c.read(recentDocumentsProvider.future)).single.id, doc.id);
    final folders = await c.read(foldersProvider(null).future);
    expect(folders.single.documentCount, 1);

    await c.read(documentActionsProvider).rename('d1', 'Luz marzo');
    expect((await c.read(documentProvider('d1').future)).title, 'Luz marzo');
  });

  test('un fallo del repositorio llega a la UI como AsyncError con el Failure', () async {
    final c = container(seed: false);
    await expectLater(
      c.read(documentProvider('no-existe').future),
      throwsA(isA<NotFoundFailure>()),
    );
  });
}
