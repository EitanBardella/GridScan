import 'package:equatable/equatable.dart';

/// Subrayado hecho en el Modo Lectura (Reflow) del lector PDF.
///
/// [start] y [end] son posiciones en el texto adaptado de la página
/// ([ReflowFormatter.format]); [text] guarda el fragmento para poder
/// exportarlo aunque cambie el algoritmo de adaptación.
class PdfHighlight extends Equatable {
  const PdfHighlight({
    required this.id,
    required this.pdfKey,
    required this.pdfName,
    required this.pageIndex,
    required this.start,
    required this.end,
    required this.text,
    this.note,
    required this.createdAt,
  });

  final String id;

  /// Huella del PDF (SHA-1 de sus bytes): identifica el archivo aunque se
  /// abra desde otra ruta o con otro nombre.
  final String pdfKey;
  final String pdfName;

  /// Página en base 0.
  final int pageIndex;
  final int start;
  final int end;
  final String text;
  final String? note;
  final DateTime createdAt;

  bool get hasNote => note != null && note!.trim().isNotEmpty;

  /// Copia con otra nota (vacía = sin nota).
  PdfHighlight withNote(String? note) => PdfHighlight(
        id: id,
        pdfKey: pdfKey,
        pdfName: pdfName,
        pageIndex: pageIndex,
        start: start,
        end: end,
        text: text,
        note: (note == null || note.trim().isEmpty) ? null : note.trim(),
        createdAt: createdAt,
      );

  @override
  List<Object?> get props => [id, pdfKey, pdfName, pageIndex, start, end, text, note, createdAt];
}
