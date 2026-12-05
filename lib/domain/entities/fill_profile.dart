import 'package:equatable/equatable.dart';

/// Campo del perfil de rellenado rápido.
enum FillField {
  fullName('Nombre completo'),
  dni('DNI'),
  cuil('CUIL'),
  address('Domicilio'),
  email('Email');

  const FillField(this.label);
  final String label;
}

/// Datos frecuentes del usuario para estampar en formularios escaneados.
/// Se guardan solo en el dispositivo.
class FillProfile extends Equatable {
  const FillProfile([this.values = const {}]);

  final Map<FillField, String> values;

  String operator [](FillField f) => values[f]?.trim() ?? '';

  bool get isEmpty => FillField.values.every((f) => this[f].isEmpty);

  /// Campos con valor, en el orden del enum.
  List<(FillField, String)> get filled => [
        for (final f in FillField.values)
          if (this[f].isNotEmpty) (f, this[f]),
      ];

  FillProfile copyWith(FillField field, String value) => FillProfile({...values, field: value.trim()});

  @override
  List<Object?> get props => [for (final f in FillField.values) this[f]];
}
