import 'package:material_ui/material_ui.dart';

/// Diálogos y hojas que devuelven su resultado **cuando la ruta ya terminó
/// de cerrarse** (animación de salida incluida), no en el instante del pop.
///
/// `showDialog`/`showModalBottomSheet` completan su Future al hacer pop,
/// mientras el contenido aún está montado y animándose. Si quien llama muta
/// estado en ese momento (Riverpod invalida consultas, se cierra el teclado,
/// se abre otra ruta) el subárbol que sale puede reconstruirse a medias y
/// disparar `_dependents.isEmpty`. Esperando a [TransitionRoute.completed],
/// toda acción posterior ocurre con el diálogo ya desmontado.
Future<T?> showSettledDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<T>(
    context: context,
    builder: builder,
    barrierColor: Theme.of(context).dialogTheme.barrierColor ?? Colors.black54,
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop,
  );
  return _pushSettled(navigator, route);
}

/// Equivalente a `showModalBottomSheet` con la misma garantía que
/// [showSettledDialog].
Future<T?> showSettledSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
}) {
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  final route = ModalBottomSheetRoute<T>(
    builder: builder,
    capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    barrierLabel: localizations.scrimLabel,
    barrierOnTapHint: localizations.scrimOnTapHint(localizations.bottomSheetLabel),
    modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
  );
  return _pushSettled(navigator, route);
}

Future<T?> _pushSettled<T>(NavigatorState navigator, TransitionRoute<T> route) async {
  final result = await navigator.push(route);
  await route.completed;
  return result;
}
