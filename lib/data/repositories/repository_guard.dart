import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' as sql;

import '../../core/errors/exceptions.dart';
import '../../core/errors/failures.dart';
import '../../core/errors/result.dart';

/// Ejecuta [action] y traduce cualquier excepción a un [Failure].
Future<Result<T>> guardResult<T>(Future<T> Function() action) async {
  try {
    return Success(await action());
  } on ValidationException catch (e) {
    return Failed(ValidationFailure(e.message));
  } on NotFoundException catch (e) {
    return Failed(NotFoundFailure(e.message));
  } on LocalDatabaseException catch (e) {
    _log(e);
    return Failed(DatabaseFailure(e.message));
  } on FileStorageException catch (e) {
    _log(e);
    return Failed(StorageFailure(e.message));
  } on PermissionDeniedException catch (e) {
    return Failed(PermissionFailure(e.message));
  } on PdfPasswordException catch (e) {
    return Failed(ValidationFailure(e.message));
  } on ScannerException catch (e) {
    _log(e);
    return Failed(UnexpectedFailure(e.message));
  } on PdfProcessingException catch (e) {
    _log(e);
    return Failed(UnexpectedFailure(e.message));
  } on OcrException catch (e) {
    _log(e);
    return Failed(UnexpectedFailure(e.message));
  } on sql.DatabaseException catch (e) {
    _log(e);
    return const Failed(DatabaseFailure());
  } on FileSystemException catch (e) {
    _log(e);
    return const Failed(StorageFailure());
  } catch (e, st) {
    _log(e, st);
    return const Failed(UnexpectedFailure());
  }
}

void _log(Object error, [StackTrace? stackTrace]) {
  debugPrint('[repository] $error');
  if (stackTrace != null) debugPrint('$stackTrace');
}
