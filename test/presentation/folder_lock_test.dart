import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/data/repositories/document_repository_impl.dart';
import 'package:gridscan/data/repositories/folder_repository_impl.dart';
import 'package:gridscan/data/services/folder_lock_service.dart';
import 'package:gridscan/domain/domain.dart';
import 'package:gridscan/presentation/providers/core_providers.dart';
import 'package:gridscan/presentation/screens/folder_screen.dart';
import 'package:gridscan/presentation/screens/main_shell.dart';
import 'package:gridscan/presentation/widgets/app_bars.dart';
import 'package:local_auth/local_auth.dart';

import '../helpers/app_harness.dart';
import '../helpers/test_env.dart';

/// Biometría falsa: respuesta configurable y registro de los motivos.
class _FakeAuth implements DeviceAuthenticator {
  bool supported = true;
  bool grant = true;
  Object? error;
  final reasons = <String>[];

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<bool> authenticate(String reason) async {
    reasons.add(reason);
    if (error case final e?) throw e;
    return grant;
  }
}

void main() {
  group('FolderLockService', () {
    test('traduce la respuesta del sistema', () async {
      final auth = _FakeAuth();
      final service = FolderLockService(auth);
      expect(await service.authenticate('Abrir'), AuthOutcome.granted);
      auth.grant = false;
      expect(await service.authenticate('Abrir'), AuthOutcome.denied);
      auth.error = const LocalAuthException(code: LocalAuthExceptionCode.userCanceled);
      expect(await service.authenticate('Abrir'), AuthOutcome.denied);
      auth.error = const LocalAuthException(code: LocalAuthExceptionCode.noCredentialsSet);
      expect(await service.authenticate('Abrir'), AuthOutcome.unavailable);
      auth
        ..error = null
        ..supported = false;
      expect(await service.authenticate('Abrir'), AuthOutcome.unavailable);
    });
  });

  group('Repositorio: contenido de carpetas protegidas', () {
    late TestEnv env;
    late DocumentRepositoryImpl docs;
    late FolderRepositoryImpl folders;

    setUp(() async {
      env = await TestEnv.create();
      docs = DocumentRepositoryImpl(database: env.database, storage: env.storage, clock: env.clock);
      folders = FolderRepositoryImpl(database: env.database, storage: env.storage);
    });

    test('se oculta en recientes, lista general y búsqueda (también subcarpetas)', () async {
      final secret = expectSuccess(await folders.createFolder(name: 'Salud'));
      final sub = expectSuccess(await folders.createFolder(name: 'Análisis', parentId: secret.id));
      final open = expectSuccess(await folders.createFolder(name: 'Facultad'));
      Future<void> doc(String id, String? folderId) async {
        final page = await env.makePage(id, '$id-p', ocr: 'informe confidencial');
        expectSuccess(await docs.saveDocument(env.makeDocument(id, title: 'Informe $id', folderId: folderId, pages: [page])));
      }

      await doc('a', secret.id);
      await doc('b', sub.id);
      await doc('c', open.id);
      await doc('d', null);

      expectSuccess(await folders.updateFolder(secret.copyWith(isLocked: true)));
      final locked = expectSuccess(await folders.getFolderById(secret.id));
      expect(locked.isLocked, isTrue, reason: 'se persiste');

      Set<String> ids(List<DocumentProject> l) => {for (final d in l) d.id};
      expect(ids(expectSuccess(await docs.getRecentDocuments())), {'c', 'd'});
      expect(ids(expectSuccess(await docs.getDocuments())), {'c', 'd'});
      expect(ids(expectSuccess(await docs.searchDocuments('confidencial'))), {'c', 'd'});
      expect(ids(expectSuccess(await docs.searchDocuments('Informe a'))), isEmpty);
      // Dentro de la carpeta (tras autenticarse) sí se ven.
      expect(ids(expectSuccess(await docs.getDocuments(folderId: secret.id))), {'a'});
      expect(ids(expectSuccess(await docs.getDocuments(folderId: sub.id))), {'b'});

      expectSuccess(await folders.updateFolder(locked.copyWith(isLocked: false)));
      expect(ids(expectSuccess(await docs.getDocuments())), {'a', 'b', 'c', 'd'});
    });
  });

  group('Archivos', () {
    late AppHarness h;
    late _FakeAuth auth;

    setUpAll(loadRealFonts);
    setUp(() async {
      auth = _FakeAuth();
      h = await AppHarness.create(
        seed: false,
        overrides: [deviceAuthenticatorProvider.overrideWithValue(auth)],
      );
    });

    Future<DocumentFolder> lockedFolder(WidgetTester tester) async {
      final f = await tester.runAsync(() async {
        final repo = h.container.read(folderRepositoryProvider);
        final created = expectSuccess(await repo.createFolder(name: 'Privado'));
        return expectSuccess(await repo.updateFolder(created.copyWith(isLocked: true)));
      });
      // Precarga también las consultas de la carpeta (FolderScreen).
      await h.prefetch(tester, folderIds: [f!.id]);
      return f;
    }

    testWidgets('carpeta protegida: oculta el contenido y pide huella al abrir', (tester) async {
      AppHarness.phoneViewport(tester);
      await lockedFolder(tester);
      await tester.pumpWidget(h.app(const MainShell(initialTab: ShellTab.files)));
      await tester.pump();

      expect(find.bySemanticsLabel(RegExp(r'^Carpeta Privado \(protegida\)')).first, findsOneWidget);
      expect(find.textContaining('Protegida', findRichText: true), findsOneWidget);
      expect(find.textContaining('archivo', findRichText: true), findsNothing);

      // Rechazada: no se abre.
      auth.grant = false;
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Carpeta Privado \(protegida\)')).first);
      await tester.pumpAndSettle();
      expect(find.byType(FolderScreen), findsNothing);
      expect(auth.reasons.single, 'Abrir "Privado"');
      expect(find.text('Autenticación cancelada'), findsOneWidget);

      // Concedida: se abre.
      auth.grant = true;
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Carpeta Privado \(protegida\)')).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(FolderScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 5)); // vence el snackbar
    });

    testWidgets('el menú de la carpeta quita la protección tras autenticarse', (tester) async {
      AppHarness.phoneViewport(tester);
      final f = await lockedFolder(tester);
      await tester.pumpWidget(h.app(const MainShell(initialTab: ShellTab.files)));
      await tester.pump();

      await tester.tap(find.byTooltip('Opciones de carpeta'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quitar protección'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(auth.reasons.single, 'Quitar la protección de "Privado"');
      final after = await tester.runAsync(() => h.container.read(folderRepositoryProvider).getFolderById(f.id));
      expect(expectSuccess(after!).isLocked, isFalse);
    });
  });
}
