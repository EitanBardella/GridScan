import 'package:equatable/equatable.dart';

/// Fallo de dominio expuesto a la capa de presentación.
sealed class Failure extends Equatable {
  const Failure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

final class DatabaseFailure extends Failure {
  const DatabaseFailure([super.message = 'No se pudo acceder a la base de datos.']);
}

final class StorageFailure extends Failure {
  const StorageFailure([super.message = 'No se pudo acceder al almacenamiento.']);
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message = 'El elemento no existe.']);
}

final class PermissionFailure extends Failure {
  const PermissionFailure([super.message = 'Permiso denegado.']);
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

final class UnexpectedFailure extends Failure {
  const UnexpectedFailure([super.message = 'Ha ocurrido un error inesperado.']);
}
