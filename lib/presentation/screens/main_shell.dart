import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/services/incoming_files_service.dart';
import '../providers/core_providers.dart';
import '../providers/scan_session_provider.dart';
import '../widgets/app_bars.dart';
import '../widgets/gridscan_logo.dart';
import '../widgets/common.dart';
import '../widgets/feedback.dart';
import 'camera_screen.dart';
import 'files_screen.dart';
import 'home_screen.dart';
import 'pdf_viewer_screen.dart';
import 'settings_screen.dart';
import 'tools_screen.dart';

/// Espera a [appStartupProvider] (abrir BD y sembrar si procede).
class AppStartupGate extends ConsumerWidget {
  const AppStartupGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(appStartupProvider)
        .when(
          data: (_) => const MainShell(),
          loading: () => const _Splash(),
          error: (e, _) => Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorBlock(
                  message: errorMessage(e),
                  onRetry: () => ref.invalidate(appStartupProvider),
                ),
              ),
            ),
          ),
        );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const GridScanLogo(size: 64),
            const SizedBox(height: 16),
            Text(AppConstants.appName, style: AppTypography.headlineLg),
          ],
        ),
      ),
    );
  }
}

/// Navegación principal: Inicio, Herramientas, [Cámara], Archivos, Ajustes.
class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key, this.initialTab = ShellTab.home});

  final ShellTab initialTab;

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  late ShellTab _tab = widget.initialTab;
  StreamSubscription<List<IncomingFile>>? _incoming;

  @override
  void initState() {
    super.initState();
    // PDFs / imágenes compartidos con GridScan: los del arranque y los que
    // lleguen con la app abierta.
    final source = ref.read(incomingFilesProvider);
    _incoming = source.updates.listen(_receive);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final files = await source.initialFiles();
      if (mounted) await _receive(files);
    });
  }

  @override
  void dispose() {
    _incoming?.cancel();
    super.dispose();
  }

  Future<void> _receive(List<IncomingFile> files) async {
    if (files.isEmpty || !mounted) return;
    // Vuelve a la raíz para no apilar el lector sobre otra pantalla abierta.
    Navigator.of(context).popUntil((r) => r.isFirst);
    await handleIncomingFiles(context, ref, files);
  }

  void _select(ShellTab tab) => setState(() => _tab = tab);

  Future<void> _openCamera([CaptureMode mode = CaptureMode.document]) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CameraScreen(initialMode: mode),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _tab == ShellTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(ShellTab.home);
      },
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: _tab.index,
          children: [
            HomeScreen(
              onOpenCamera: () => _openCamera(),
              onOpenFiles: () => _select(ShellTab.files),
            ),
            ToolsScreen(onOpenCamera: _openCamera),
            const FilesScreen(),
            const SettingsScreen(),
          ],
        ),
        bottomNavigationBar: GridScanBottomNav(
          current: _tab,
          onSelect: _select,
          onCamera: _openCamera,
        ),
      ),
    );
  }
}
