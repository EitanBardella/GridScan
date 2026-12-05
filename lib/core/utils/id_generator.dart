import 'package:uuid/uuid.dart';

/// Generador de identificadores únicos para entidades.
abstract final class IdGenerator {
  static const Uuid _uuid = Uuid();

  static String newId() => _uuid.v4();
}
