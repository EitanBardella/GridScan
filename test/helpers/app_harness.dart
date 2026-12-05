import 'dart:io';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/theme/app_theme.dart';
import 'package:gridscan/data/services/seed_data_service.dart';
import 'package:gridscan/data/services/settings_store.dart';
import 'package:gridscan/presentation/providers/core_providers.dart';
import 'package:gridscan/presentation/providers/settings_provider.dart';
import 'package:gridscan/presentation/providers/document_providers.dart';
import 'package:gridscan/presentation/providers/folder_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'test_env.dart';

/// Arnés para tests de widgets: BD/almacenamiento temporales, datos de
/// ejemplo y consultas precargadas (la E/S real no avanza dentro del
/// `FakeAsync` de `testWidgets`, así que se resuelve con `runAsync`).
class AppHarness {
  AppHarness._(this.env, this.container);

  final TestEnv env;
  final ProviderContainer container;

  /// Debe llamarse desde `setUp` (fuera de FakeAsync).
  static Future<AppHarness> create({bool seed = true, List<Override> overrides = const []}) async {
    AppTypography.useGoogleFonts = false;
    final env = await TestEnv.create();
    if (seed) {
      await SeedDataService(database: env.database, storage: env.storage).seed();
    }
    final container = ProviderContainer(
      retry: appProviderRetry,
      overrides: [
        localDatabaseServiceProvider.overrideWithValue(env.database),
        fileStorageServiceProvider.overrideWithValue(env.storage),
        seedDemoDataProvider.overrideWithValue(false),
        settingsStoreProvider.overrideWithValue(InMemorySettingsStore()),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    return AppHarness._(env, container);
  }

  /// Resuelve las consultas que usan las pantallas principales.
  Future<void> prefetch(WidgetTester tester, {List<String> folderIds = const []}) async {
    await tester.runAsync(() async {
      await container.read(appStartupProvider.future);
      await container.read(recentDocumentsProvider.future);
      await container.read(documentsProvider(allDocumentsQuery).future);
      await container.read(
        documentsProvider((folderId: null, onlyUnfiled: true, sort: allDocumentsQuery.sort)).future,
      );
      await container.read(foldersProvider(null).future);
      for (final id in folderIds) {
        await container.read(folderProvider(id).future);
        await container.read(foldersProvider(id).future);
        await container.read(
          documentsProvider((folderId: id, onlyUnfiled: false, sort: allDocumentsQuery.sort)).future,
        );
      }
    });
  }

  Widget app(Widget home) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          home: home,
        ),
      );

  /// Fija un viewport de teléfono (360×780 dp).
  static void phoneViewport(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// Deja que las miniaturas de disco se carguen con E/S y decodificación
  /// reales (`precacheImage` no completa dentro de `runAsync`).
  static Future<void> precacheImages(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump();
    }
  }
}

/// Registra fuentes reales para capturas legibles: iconos Material Symbols y
/// Lucide de sus paquetes, y Segoe UI (Windows) como sustituta de Inter.
Future<void> loadRealFonts() async {
  Future<void> load(String family, Iterable<String> paths) async {
    final existing = paths.where((f) => File(f).existsSync()).toList();
    if (existing.isEmpty) return;
    final loader = FontLoader(family);
    for (final path in existing) {
      loader.addFont(File(path).readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }

  // `Isolate.resolvePackageUri` no está disponible en flutter_test:
  // se resuelve con .dart_tool/package_config.json.
  final configFile = File(p.join('.dart_tool', 'package_config.json'));
  final config = jsonDecode(await configFile.readAsString()) as Map<String, dynamic>;
  Future<String> pkgDir(String package) async {
    final entry = (config['packages'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((e) => e['name'] == package);
    return configFile.absolute.uri.resolve(entry['rootUri'] as String).toFilePath();
  }

  final symbols = await pkgDir('material_symbols_icons');
  final lucide = await pkgDir('lucide_icons_flutter');
  await load('packages/material_symbols_icons/MaterialSymbolsOutlined', [
    p.join(symbols, 'lib', 'fonts', 'MaterialSymbolsOutlined.ttf'),
  ]);
  await load('packages/lucide_icons_flutter/Lucide', [p.join(lucide, 'assets', 'lucide.ttf')]);
  const win = r'C:\Windows\Fonts';
  await load(AppTypography.fontFamily, [
    p.join(win, 'segoeui.ttf'),
    p.join(win, 'seguisb.ttf'),
    p.join(win, 'segoeuib.ttf'),
  ]);
  await load('monospace', [p.join(win, 'consola.ttf')]);
}
