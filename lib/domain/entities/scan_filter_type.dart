/// Filtro de imagen aplicado a una página escaneada.
///
/// `storageKey` es el valor persistido; no cambiarlo una vez publicado.
enum ScanFilterType {
  /// Imagen tal cual fue capturada (solo recorte y perspectiva).
  original('original', 'Original'),

  /// "Magic Color V2": realce adaptativo de contraste (filtro por defecto).
  magicColor('magic_color', 'Magic Color'),

  /// "Filtro HD": nitidez y contraste reforzados para texto pequeño.
  enhanced('enhanced', 'Mejorado HD'),

  /// Escala de grises.
  grayscale('grayscale', 'Escala de grises'),

  /// Blanco y negro binarizado, ideal para OCR y documentos de texto.
  blackAndWhite('black_white', 'Blanco y negro');

  const ScanFilterType(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static const ScanFilterType defaultFilter = ScanFilterType.magicColor;

  static ScanFilterType fromStorageKey(String? key) {
    for (final type in values) {
      if (type.storageKey == key) return type;
    }
    return defaultFilter;
  }
}
