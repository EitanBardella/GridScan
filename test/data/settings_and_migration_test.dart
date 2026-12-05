import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/constants/app_constants.dart';
import 'package:gridscan/data/datasources/local_database_service.dart';
import 'package:gridscan/data/services/settings_store.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:gridscan/presentation/providers/settings_provider.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/test_env.dart';

void main() {
  group('Ajustes persistentes (shared_preferences)', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('valores por defecto si no hay nada guardado', () async {
      expect(await SharedPreferencesSettingsStore().load(), const AppSettings());
    });

    test('ida y vuelta de todas las claves', () async {
      const custom = AppSettings(
        autoEdgeDetection: false,
        watermark: true,
        biometricLock: false,
        cloudSync: true,
        defaultFilter: ScanFilterType.grayscale,
        defaultPageSize: PdfPageSize.letter,
        fileNamePrefix: 'Facultad_',
      );
      await SharedPreferencesSettingsStore().save(custom);
      expect(await SharedPreferencesSettingsStore().load(), custom);
    });

    test('un cambio en Ajustes sobrevive a reiniciar la app', () async {
      ProviderContainer boot() {
        final c = ProviderContainer();
        addTearDown(c.dispose);
        return c;
      }

      final first = boot();
      await first.read(settingsProvider.notifier).load();
      await first
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(watermark: true, defaultFilter: ScanFilterType.blackAndWhite));

      final second = boot(); // "reinicio": contenedor nuevo, mismas preferencias
      expect(second.read(settingsProvider), const AppSettings());
      await second.read(settingsProvider.notifier).load();
      expect(second.read(settingsProvider).watermark, isTrue);
      expect(second.read(settingsProvider).defaultFilter, ScanFilterType.blackAndWhite);
    });

    test('tamaño de página y prefijo: valores por defecto y claves desconocidas', () async {
      const d = AppSettings();
      expect(d.defaultPageSize, PdfPageSize.auto);
      expect(d.fileNamePrefix, 'GridScan_');
      SharedPreferences.setMockInitialValues({
        SharedPreferencesSettingsStore.kPageSize: 'tabloide',
        SharedPreferencesSettingsStore.kFileNamePrefix: 'Apuntes/<2026>_',
      });
      final loaded = await SharedPreferencesSettingsStore().load();
      expect(loaded.defaultPageSize, PdfPageSize.auto);
      expect(loaded.fileNamePrefix, 'Apuntes2026_', reason: 'se limpian caracteres no válidos');
    });

    test('el prefijo define el título de los escaneos nuevos', () {
      final date = DateTime(2026, 3, 4, 9, 5);
      expect(const AppSettings().newDocumentTitle(date), 'GridScan_2026-03-04_0905');
      expect(const AppSettings(fileNamePrefix: 'Apuntes_').newDocumentTitle(date), 'Apuntes_2026-03-04_0905');
      expect(const AppSettings(fileNamePrefix: '').newDocumentTitle(date), '2026-03-04_0905');
      expect(AppSettings.sanitizePrefix('a' * 40).length, AppSettings.maxPrefixLength);
      expect(AppSettings.sanitizePrefix('Fac{yyyy}:'), 'Facyyyy');
    });

    test('el prefijo y el tamaño sobreviven a reiniciar la app', () async {
      final first = ProviderContainer();
      addTearDown(first.dispose);
      await first.read(settingsProvider.notifier).load();
      await first
          .read(settingsProvider.notifier)
          .update((s) => s.copyWith(fileNamePrefix: 'Facultad_', defaultPageSize: PdfPageSize.a4));
      final second = ProviderContainer();
      addTearDown(second.dispose);
      await second.read(settingsProvider.notifier).load();
      expect(second.read(settingsProvider).fileNamePrefix, 'Facultad_');
      expect(second.read(settingsProvider).defaultPageSize, PdfPageSize.a4);
    });

    test('si el almacén falla se mantienen los valores por defecto', () async {
      final c = ProviderContainer(overrides: [settingsStoreProvider.overrideWithValue(_BrokenStore())]);
      addTearDown(c.dispose);
      await c.read(settingsProvider.notifier).load();
      await c.read(settingsProvider.notifier).update((s) => s.copyWith(watermark: true));
      expect(c.read(settingsProvider).watermark, isTrue, reason: 'la UI no se bloquea');
    });
  });

  test('migración v1 → v2 añade cropped_image_path conservando los datos', () async {
    sqfliteFfiInit();
    final env = await TestEnv.create();
    final path = p.join(env.root.path, 'legacy.db');

    // Base creada por la versión 1 de la app (sin la columna nueva).
    final v1Schema = [
      for (final ddl in LocalDatabaseService.schema)
        ddl
            .replaceAll('      ${DbCols.croppedImagePath} TEXT,\n', '')
            .replaceAll('      ${DbCols.brightness} INTEGER NOT NULL DEFAULT 0,\n', '')
            .replaceAll('      ${DbCols.contrast} INTEGER NOT NULL DEFAULT 0,\n', '')
            .replaceAll('      ${DbCols.isLocked} INTEGER NOT NULL DEFAULT 0,\n', ''),
    ];
    final legacy = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final ddl in v1Schema) {
            await db.execute(ddl);
          }
        },
      ),
    );
    await legacy.insert('documents', {
      'id': 'd1', 'title': 'Antiguo', 'kind': 'document', 'created_at': 0, 'updated_at': 0,
    });
    await legacy.insert('pages', {
      'id': 'p1', 'document_id': 'd1', 'page_order': 0, 'original_image_path': '/x.jpg',
      'filter': 'original', 'created_at': 0,
    });
    final before = await legacy.rawQuery('PRAGMA table_info(pages)');
    expect(before.map((c) => c['name']), isNot(contains(DbCols.croppedImagePath)));
    await legacy.close();

    final service = LocalDatabaseService(factory: databaseFactoryFfi, path: path);
    addTearDown(service.close);
    final db = await service.database;
    expect(await db.getVersion(), AppConstants.databaseVersion);
    final columns = await db.rawQuery('PRAGMA table_info(pages)');
    expect(columns.map((c) => c['name']), contains(DbCols.croppedImagePath));
    final row = (await db.query('pages')).single;
    expect(row['original_image_path'], '/x.jpg');
    expect(row[DbCols.croppedImagePath], isNull);
    // v3: ajustes de imagen y carpetas protegidas con valores por defecto.
    expect(row[DbCols.brightness], 0);
    expect(row[DbCols.contrast], 0);
    final folderCols = await db.rawQuery('PRAGMA table_info(folders)');
    expect(folderCols.map((c) => c['name']), contains(DbCols.isLocked));
  });
}

class _BrokenStore implements SettingsStore {
  @override
  Future<AppSettings> load() => Future.error(StateError('sin plugin'));
  @override
  Future<void> save(AppSettings settings) => Future.error(StateError('sin plugin'));
}
