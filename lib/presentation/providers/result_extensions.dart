import '../../core/errors/result.dart';

extension ResultUnwrap<T> on Result<T> {
  /// Devuelve el valor o lanza el [Failure], para que los `FutureProvider`
  /// lo expongan como `AsyncError` con el mensaje listo para la UI.
  T unwrap() => switch (this) {
    Success(:final value) => value,
    Failed(:final failure) => throw failure,
  };
}
