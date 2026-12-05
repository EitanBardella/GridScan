/// Excepciones lanzadas por la capa `data/`.
///
/// Los repositorios las capturan y las traducen a [Failure]s
/// (ver `failures.dart`) para que nunca lleguen a `presentation/`.
sealed class AppException implements Exception {
  const AppException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message${cause != null ? ' ($cause)' : ''}';
}

/// Error de lectura/escritura en base de datos local.
final class LocalDatabaseException extends AppException {
  const LocalDatabaseException(super.message, [super.cause]);
}

/// Error del sistema de archivos (imágenes de página, PDFs exportados…).
final class FileStorageException extends AppException {
  const FileStorageException(super.message, [super.cause]);
}

/// El recurso solicitado no existe.
final class NotFoundException extends AppException {
  const NotFoundException(super.message, [super.cause]);
}

/// Permiso del sistema denegado (cámara, almacenamiento…).
final class PermissionDeniedException extends AppException {
  const PermissionDeniedException(super.message, [super.cause]);
}

/// Datos de entrada no válidos (título vacío, orden de páginas incompleto…).
final class ValidationException extends AppException {
  const ValidationException(super.message, [super.cause]);
}

/// Fallo del escáner nativo, la galería o el recortador.
final class ScannerException extends AppException {
  const ScannerException(super.message, [super.cause]);
}

/// Fallo al generar, leer o manipular un PDF.
final class PdfProcessingException extends AppException {
  const PdfProcessingException(super.message, [super.cause]);
}

/// El PDF está cifrado y la contraseña falta o es incorrecta.
final class PdfPasswordException extends AppException {
  const PdfPasswordException(super.message, [super.cause]);
}

/// El reconocimiento de texto no está disponible o falló.
final class OcrException extends AppException {
  const OcrException(super.message, [super.cause]);
}
