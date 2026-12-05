import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/profile_store.dart';
import '../../domain/entities/fill_profile.dart';

export '../../domain/entities/fill_profile.dart';

final profileStoreProvider = Provider<ProfileStore>((ref) => SharedPreferencesProfileStore());

/// Perfil de rellenado rápido. Se carga de forma perezosa la primera vez que
/// se lee (no retrasa el arranque) y cada cambio se guarda en segundo plano.
class FillProfileController extends AsyncNotifier<FillProfile> {
  @override
  Future<FillProfile> build() async {
    try {
      return await ref.read(profileStoreProvider).load();
    } catch (e) {
      debugPrint('[profile] no se pudo cargar: $e');
      return const FillProfile();
    }
  }

  Future<void> save(FillProfile profile) async {
    state = AsyncData(profile);
    try {
      await ref.read(profileStoreProvider).save(profile);
    } catch (e) {
      debugPrint('[profile] no se pudo guardar: $e');
    }
  }
}

final fillProfileProvider = AsyncNotifierProvider<FillProfileController, FillProfile>(FillProfileController.new);
