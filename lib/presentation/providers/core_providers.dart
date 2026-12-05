import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/file_storage_service.dart';
import '../../data/datasources/local_database_service.dart';
import '../../data/repositories/document_repository_impl.dart';
import '../../data/repositories/folder_repository_impl.dart';
import '../../data/repositories/pdf_highlight_repository.dart';
import '../../data/services/backup_service.dart';
import '../../data/services/folder_lock_service.dart';
import '../../data/services/incoming_files_service.dart';
import '../../data/services/seed_data_service.dart';
import '../../core/errors/failures.dart';
import '../../domain/domain.dart';
import 'settings_provider.dart';

/// `flutter run --dart-define=SEED_DEMO_DATA=true` carga datos de ejemplo
/// al arrancar si la base de datos está vacía. Se puede sobrescribir en tests.
final seedDemoDataProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('SEED_DEMO_DATA'),
);

// --- Servicios ----------------------------------------------------------------

final localDatabaseServiceProvider = Provider<LocalDatabaseService>((ref) {
  final service = LocalDatabaseService();
  ref.onDispose(service.close);
  return service;
});

final fileStorageServiceProvider = Provider<FileStorageService>(
  (ref) => FileStorageService(),
);

final seedDataServiceProvider = Provider<SeedDataService>(
  (ref) => SeedDataService(
    database: ref.watch(localDatabaseServiceProvider),
    storage: ref.watch(fileStorageServiceProvider),
  ),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    database: ref.watch(localDatabaseServiceProvider),
    storage: ref.watch(fileStorageServiceProvider),
  ),
);

/// Archivos recibidos de otras apps ("Abrir con" / "Compartir").
final incomingFilesProvider = Provider<IncomingFilesSource>(
  (ref) => MethodChannelIncomingFiles.supported ? MethodChannelIncomingFiles() : const NoIncomingFiles(),
);

/// Huella / credencial del dispositivo para carpetas protegidas.
final deviceAuthenticatorProvider = Provider<DeviceAuthenticator>((ref) => LocalAuthAuthenticator());

final folderLockServiceProvider = Provider<FolderLockService>(
  (ref) => FolderLockService(ref.watch(deviceAuthenticatorProvider)),
);

// --- Repositorios ---------------------------------------------------------------

final documentRepositoryProvider = Provider<DocumentRepository>(
  (ref) => DocumentRepositoryImpl(
    database: ref.watch(localDatabaseServiceProvider),
    storage: ref.watch(fileStorageServiceProvider),
  ),
);

final folderRepositoryProvider = Provider<FolderRepository>(
  (ref) => FolderRepositoryImpl(
    database: ref.watch(localDatabaseServiceProvider),
    storage: ref.watch(fileStorageServiceProvider),
  ),
);

/// Subrayados del Modo Lectura del lector PDF.
final pdfHighlightRepositoryProvider = Provider<PdfHighlightRepository>(
  (ref) => PdfHighlightRepository(database: ref.watch(localDatabaseServiceProvider)),
);

// --- Arranque -------------------------------------------------------------------

/// Abre la base de datos y, si [seedDemoDataProvider] está activo, siembra
/// datos de ejemplo. La UI debe esperar a este provider antes de mostrar datos.
final appStartupProvider = FutureProvider<void>((ref) async {
  await ref.watch(localDatabaseServiceProvider).database;
  // Nunca lanza: si fallan las preferencias se usan los valores por defecto.
  await ref.read(settingsProvider.notifier).load();
  if (ref.watch(seedDemoDataProvider)) {
    await ref.watch(seedDataServiceProvider).seedIfEmpty();
  }
});

// --- Reintentos -------------------------------------------------------------------

/// Política de reintento para `ProviderScope` / `ProviderContainer`.
///
/// Riverpod 3 reintenta por defecto los providers que fallan. Los [Failure]
/// de dominio (no encontrado, validación…) son deterministas: reintentarlos
/// solo retrasaría el error en la UI. Los demás errores usan el backoff
/// por defecto, limitado a 3 intentos.
Duration? appProviderRetry(int retryCount, Object error) {
  if (error is Failure) return null;
  return ProviderContainer.defaultRetry(retryCount, error, maxRetries: 3);
}
