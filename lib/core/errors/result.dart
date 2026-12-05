import 'failures.dart';

/// Resultado tipado de una operación: [Success] o [Failed].
///
/// ```dart
/// final result = await repo.getById(id);
/// switch (result) {
///   case Success(:final value): ...
///   case Failed(:final failure): ...
/// }
/// ```
sealed class Result<T> {
  const Result();

  const factory Result.success(T value) = Success<T>;
  const factory Result.failed(Failure failure) = Failed<T>;

  bool get isSuccess => this is Success<T>;
  bool get isFailed => this is Failed<T>;

  T? get valueOrNull => switch (this) {
        Success(:final value) => value,
        Failed() => null,
      };

  Failure? get failureOrNull => switch (this) {
        Success() => null,
        Failed(:final failure) => failure,
      };

  R fold<R>(R Function(Failure failure) onError, R Function(T value) onSuccess) {
    return switch (this) {
      Success(:final value) => onSuccess(value),
      Failed(:final failure) => onError(failure),
    };
  }

  Result<R> map<R>(R Function(T value) transform) {
    return switch (this) {
      Success(:final value) => Success(transform(value)),
      Failed(:final failure) => Failed(failure),
    };
  }
}

final class Success<T> extends Result<T> {
  const Success(this.value);
  final T value;
}

final class Failed<T> extends Result<T> {
  const Failed(this.failure);
  final Failure failure;
}

/// Atajo para `Future<Result<T>>`.
typedef AsyncResult<T> = Future<Result<T>>;
