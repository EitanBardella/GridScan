import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/exceptions.dart';
import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';
import '../../core/theme/app_theme.dart';

/// Mensaje legible de un error de provider o repositorio.
String errorMessage(Object error) => switch (error) {
  Failure() => error.message,
  AppException() => error.message,
  _ => 'Ha ocurrido un error inesperado.',
};

void showAppSnack(
  BuildContext context,
  String message, {
  IconData icon = Symbols.check_circle,
  bool error = false,
  String? tag,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              error ? Symbols.error : icon,
              size: 20,
              color: error
                  ? AppColors.errorContainer
                  : AppColors.secondaryFixedDim,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
            if (tag != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: AppRadius.smAll,
                ),
                child: Text(
                  tag,
                  style: AppTypography.labelSm.copyWith(
                    color: AppColors.inversePrimary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
}

/// Muestra el resultado de una operación de repositorio.
/// Devuelve `true` si fue un éxito.
bool showResult<T>(BuildContext context, Result<T> result, {String? success}) {
  switch (result) {
    case Success():
      if (success != null) showAppSnack(context, success);
      return true;
    case Failed(:final failure):
      showAppSnack(context, failure.message, error: true);
      return false;
  }
}

/// Snackbar persistente con indicador de progreso (se reemplaza al
/// mostrar el resultado).
void showProgressSnack(BuildContext context, String label) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(minutes: 5),
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.secondaryFixedDim,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    );
}

void hideSnack(BuildContext context) =>
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();

/// Ejecuta una operación pesada mostrando progreso. Devuelve su resultado o
/// `null` si falló (el error ya se mostró). Con [success] muestra un aviso
/// al terminar; si no, solo retira el progreso.
Future<T?> runTask<T>(
  BuildContext context,
  String progressLabel,
  Future<T> Function() action, {
  String Function(T value)? success,
}) async {
  showProgressSnack(context, progressLabel);
  try {
    final value = await action();
    if (context.mounted) {
      if (success != null) {
        showAppSnack(context, success(value));
      } else {
        hideSnack(context);
      }
    }
    return value;
  } catch (e) {
    if (context.mounted) showAppSnack(context, errorMessage(e), error: true);
    return null;
  }
}
