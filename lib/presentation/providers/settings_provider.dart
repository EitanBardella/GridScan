import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/settings_store.dart';
import '../../domain/domain.dart';

export '../../domain/entities/app_settings.dart';

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => SharedPreferencesSettingsStore(),
);

/// Estado de Ajustes persistido en [SettingsStore].
///
/// Arranca con los valores por defecto; [load] (invocado desde
/// `appStartupProvider`) los sustituye por los guardados. Cada [update] se
/// guarda en segundo plano: un fallo de escritura nunca bloquea la UI.
class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => const AppSettings();

  SettingsStore get _store => ref.read(settingsStoreProvider);

  Future<void> load() async {
    try {
      state = await _store.load();
    } catch (e) {
      debugPrint('[settings] no se pudieron cargar: $e');
    }
  }

  Future<void> update(AppSettings Function(AppSettings s) change) async {
    final next = change(state);
    if (next == state) return;
    state = next;
    try {
      await _store.save(next);
    } catch (e) {
      debugPrint('[settings] no se pudieron guardar: $e');
    }
  }
}

final settingsProvider =
    NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
