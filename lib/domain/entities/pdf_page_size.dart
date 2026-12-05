/// Tamaño de hoja al exportar imágenes a PDF.
enum PdfPageSize {
  /// La hoja adopta la proporción de cada imagen (sin márgenes).
  auto('Auto-ajustar', 'auto'),
  a4('A4', 'a4'),
  letter('Carta', 'letter');

  const PdfPageSize(this.label, this.storageKey);

  final String label;

  /// Valor persistido en Ajustes (estable aunque cambie la etiqueta).
  final String storageKey;

  static PdfPageSize fromStorageKey(String? key) =>
      values.firstWhere((v) => v.storageKey == key, orElse: () => auto);
}
