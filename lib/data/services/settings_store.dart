import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/domain.dart';

/// Persistencia de [AppSettings].
abstract interface class SettingsStore {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}

/// Implementación con `shared_preferences` (NSUserDefaults / SharedPreferences).
class SharedPreferencesSettingsStore implements SettingsStore {
  SharedPreferencesSettingsStore([Future<SharedPreferences> Function()? instance])
      : _instance = instance ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _instance;

  static const _prefix = 'settings.';
  static const kAutoEdge = '${_prefix}autoEdgeDetection';
  static const kWatermark = '${_prefix}watermark';
  static const kBiometric = '${_prefix}biometricLock';
  static const kCloudSync = '${_prefix}cloudSync';
  static const kDefaultFilter = '${_prefix}defaultFilter';
  static const kPageSize = '${_prefix}defaultPageSize';
  static const kFileNamePrefix = '${_prefix}fileNamePrefix';

  @override
  Future<AppSettings> load() async {
    final prefs = await _instance();
    const d = AppSettings();
    return AppSettings(
      autoEdgeDetection: prefs.getBool(kAutoEdge) ?? d.autoEdgeDetection,
      watermark: prefs.getBool(kWatermark) ?? d.watermark,
      biometricLock: prefs.getBool(kBiometric) ?? d.biometricLock,
      cloudSync: prefs.getBool(kCloudSync) ?? d.cloudSync,
      defaultFilter: ScanFilterType.fromStorageKey(prefs.getString(kDefaultFilter)),
      defaultPageSize: PdfPageSize.fromStorageKey(prefs.getString(kPageSize)),
      fileNamePrefix: AppSettings.sanitizePrefix(prefs.getString(kFileNamePrefix) ?? d.fileNamePrefix),
    );
  }

  @override
  Future<void> save(AppSettings s) async {
    final prefs = await _instance();
    await Future.wait([
      prefs.setBool(kAutoEdge, s.autoEdgeDetection),
      prefs.setBool(kWatermark, s.watermark),
      prefs.setBool(kBiometric, s.biometricLock),
      prefs.setBool(kCloudSync, s.cloudSync),
      prefs.setString(kDefaultFilter, s.defaultFilter.storageKey),
      prefs.setString(kPageSize, s.defaultPageSize.storageKey),
      prefs.setString(kFileNamePrefix, s.fileNamePrefix),
    ]);
  }
}

/// Implementación en memoria (tests y entornos sin plugin).
class InMemorySettingsStore implements SettingsStore {
  InMemorySettingsStore([this.value = const AppSettings()]);

  AppSettings value;
  int saves = 0;

  @override
  Future<AppSettings> load() async => value;

  @override
  Future<void> save(AppSettings settings) async {
    value = settings;
    saves++;
  }
}
