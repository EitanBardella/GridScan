import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'presentation/providers/core_providers.dart';
import 'presentation/screens/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // PDFium (pdfrx): lector, texto nativo y herramientas PDF.
  await pdfrxFlutterInitialize();
  runApp(
    const ProviderScope(retry: appProviderRetry, child: GridScanApp()),
  );
}

class GridScanApp extends StatelessWidget {
  const GridScanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      themeMode: ThemeMode.light,
      home: const AppStartupGate(),
    );
  }
}
