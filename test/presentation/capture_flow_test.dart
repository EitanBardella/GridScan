import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/failures.dart';
import 'package:gridscan/core/errors/result.dart';
import 'package:gridscan/data/services/scanner_engine_service.dart';
import 'package:gridscan/data/services/settings_store.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:gridscan/presentation/providers/core_providers.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/providers/scan_session_provider.dart';
import 'package:gridscan/presentation/providers/settings_provider.dart';
import 'package:image/image.dart' as img;

import '../helpers/test_env.dart';

class _FakeGallery implements GalleryImagePicker {
  _FakeGallery(this.paths);
  final List<String> paths;
  @override
  Future<List<String>> pickImages({int? limit}) async => paths;
}

class _FakeNativeScanner implements NativeDocumentScanner {
  _FakeNativeScanner(this.paths);
  final List<String> paths;
  @override
  Future<List<String>?> scan({required int maxPages}) async => paths;
}

void main() {
  late TestEnv env;
  late InMemorySettingsStore settings;

  setUp(() async {
    env = await TestEnv.create();
    settings = InMemorySettingsStore();
  });

  ProviderContainer container({ScannerEngineService? engine}) {
    final c = ProviderContainer(
      retry: appProviderRetry,
      overrides: [
        localDatabaseServiceProvider.overrideWithValue(env.database),
        fileStorageServiceProvider.overrideWithValue(env.storage),
        seedDemoDataProvider.overrideWithValue(false),
        settingsStoreProvider.overrideWithValue(settings),
        if (engine != null) scannerEngineProvider.overrideWithValue(engine),
      ],
    );
    addTearDown(c.dispose);
    // Mantiene viva la sesión autoDispose durante el test.
    c.listen(scanSessionProvider, (_, _) {});
    return c;
  }

  Future<DocumentProject> load(ProviderContainer c, String id) =>
      c.read(documentProvider(id).future);

  test('modo Documento: captura simulada → documento con filtro predeterminado', () async {
    final c = container();
    await c.read(appStartupProvider.future);
    final session = c.read(scanSessionProvider.notifier);

    expect(await session.capture(), isNull);
    expect(c.read(scanSessionProvider).count, 1);

    final id = expectSuccess(await session.finish());
    final doc = await load(c, id);
    final page = doc.pages.single;

    expect(doc.kind, DocumentKind.document);
    expect(page.filter, ScanFilterType.magicColor);
    expect(File(page.processedImagePath!).existsSync(), isTrue);
    expect(File(page.thumbnailPath!).existsSync(), isTrue);
    expect(page.processedImagePath, isNot(page.originalImagePath));
    expect(c.read(scanSessionProvider).count, 0, reason: 'la sesión se vacía');
  });

  test('el filtro predeterminado sale de Ajustes', () async {
    settings.value = const AppSettings(defaultFilter: ScanFilterType.blackAndWhite);
    final c = container();
    await c.read(appStartupProvider.future);
    final session = c.read(scanSessionProvider.notifier);
    await session.capture();
    final doc = await load(c, expectSuccess(await session.finish()));
    expect(doc.pages.single.filter, ScanFilterType.blackAndWhite);
  });

  test('el prefijo de Ajustes da nombre a los escaneos nuevos', () async {
    settings.value = const AppSettings(fileNamePrefix: 'Facultad_');
    final c = container();
    await c.read(appStartupProvider.future);
    final session = c.read(scanSessionProvider.notifier);
    await session.capture();
    final doc = await load(c, expectSuccess(await session.finish()));
    expect(doc.title, matches(RegExp(r'^Facultad_\d{4}-\d{2}-\d{2}_\d{4}$')));
  });

  test('modo DNI: anverso y reverso se combinan en una página A4', () async {
    final c = container();
    await c.read(appStartupProvider.future);
    final session = c.read(scanSessionProvider.notifier)..setMode(CaptureMode.idCard);
    await session.capture();
    await session.capture();

    final doc = await load(c, expectSuccess(await session.finish()));
    expect(doc.kind, DocumentKind.idCard);
    expect(doc.pageCount, 1);
    final sheet = img.decodeImage(File(doc.pages.single.originalImagePath).readAsBytesSync())!;
    expect(sheet.height / sheet.width, closeTo(297 / 210, 0.01));
  });

  test('Lote con destino: añade las páginas al final del documento existente', () async {
    final c = container();
    await c.read(appStartupProvider.future);
    final existing = await env.makePage('doc', 'p0');
    expectSuccess(await c.read(documentActionsProvider).save(env.makeDocument('doc', pages: [existing])));

    final session = c.read(scanSessionProvider.notifier)..setMode(CaptureMode.batch);
    for (var i = 0; i < 3; i++) {
      await session.capture();
    }
    expect(c.read(scanSessionProvider).count, 3);
    expectSuccess(await session.finish(targetDocumentId: 'doc'));

    final doc = await load(c, 'doc');
    expect(doc.pageCount, 4);
    expect(doc.pages.first.id, 'p0');
    expect(doc.pages.map((p) => p.order), [0, 1, 2, 3]);
  });

  test('importar desde la galería crea un documento con una página por foto', () async {
    final dir = await Directory.systemTemp.createTemp('pick_');
    addTearDown(() => dir.delete(recursive: true));
    final photos = [
      for (var i = 0; i < 2; i++)
        (File('${dir.path}/$i.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 60, height: 80)))).path,
    ];
    final c = container(engine: ScannerEngineService(gallery: _FakeGallery(photos)));
    await c.read(appStartupProvider.future);

    final id = expectSuccess(await c.read(captureSaverProvider).importGalleryAsDocument());
    final doc = await load(c, id!);
    expect(doc.pageCount, 2);
    // Las fotos se copian a la app: los temporales pueden desaparecer.
    for (final p in doc.pages) {
      expect(p.originalImagePath.startsWith(env.root.path), isTrue);
    }
  });

  test('galería cancelada → Success(null) sin crear nada', () async {
    final c = container(engine: ScannerEngineService(gallery: _FakeGallery(const [])));
    await c.read(appStartupProvider.future);
    expect(expectSuccess(await c.read(captureSaverProvider).importGalleryAsDocument()), isNull);
    expect(await c.read(documentsProvider(allDocumentsQuery).future), isEmpty);
  });

  test('guardar sin capturas → ValidationFailure', () async {
    final c = container();
    final r = await c.read(scanSessionProvider.notifier).finish();
    expect((r as Failed).failure, isA<ValidationFailure>());
  });

  test('escáner nativo: la página se guarda como Original, sin el filtro de Ajustes', () async {
    final dir = await Directory.systemTemp.createTemp('scan_');
    addTearDown(() => dir.delete(recursive: true));
    final path = (File('${dir.path}/scan.jpg')..writeAsBytesSync(img.encodeJpg(img.Image(width: 60, height: 80)))).path;
    final c = container(engine: ScannerEngineService(nativeScanner: _FakeNativeScanner([path])));
    await c.read(appStartupProvider.future);
    expect(c.read(settingsProvider).defaultFilter, isNot(ScanFilterType.original));

    final session = c.read(scanSessionProvider.notifier);
    expect(await session.capture(), isNull);
    final doc = await load(c, expectSuccess(await session.finish()));
    final page = doc.pages.single;
    expect(page.filter, ScanFilterType.original);
    expect(page.processedImagePath, isNull, reason: 'se muestra la imagen del escáner tal cual');
    expect(page.thumbnailPath, isNotNull);
  });
}
