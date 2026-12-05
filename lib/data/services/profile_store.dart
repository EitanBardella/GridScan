import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/fill_profile.dart';

/// Persistencia del perfil de rellenado rápido.
abstract interface class ProfileStore {
  Future<FillProfile> load();
  Future<void> save(FillProfile profile);
}

class SharedPreferencesProfileStore implements ProfileStore {
  SharedPreferencesProfileStore([Future<SharedPreferences> Function()? instance])
      : _instance = instance ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _instance;

  static String key(FillField f) => 'profile.${f.name}';

  @override
  Future<FillProfile> load() async {
    final prefs = await _instance();
    return FillProfile({
      for (final f in FillField.values)
        if (prefs.getString(key(f)) case final v? when v.trim().isNotEmpty) f: v,
    });
  }

  @override
  Future<void> save(FillProfile profile) async {
    final prefs = await _instance();
    await Future.wait([
      for (final f in FillField.values)
        profile[f].isEmpty ? prefs.remove(key(f)) : prefs.setString(key(f), profile[f]),
    ]);
  }
}

class InMemoryProfileStore implements ProfileStore {
  InMemoryProfileStore([this.value = const FillProfile()]);

  FillProfile value;

  @override
  Future<FillProfile> load() async => value;

  @override
  Future<void> save(FillProfile profile) async => value = profile;
}
