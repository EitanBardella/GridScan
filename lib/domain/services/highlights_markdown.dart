import '../entities/pdf_highlight.dart';

/// Exporta los subrayados de un PDF a Markdown:
///
/// ```markdown
/// # Título
///
/// ## Página 3
///
/// > Fragmento subrayado
///
/// **Nota:** comentario
/// ```
abstract final class HighlightsMarkdown {
  static String build(String title, List<PdfHighlight> highlights, {DateTime? exportedAt}) {
    final out = StringBuffer('# ${_inline(title)}\n');
    final date = exportedAt;
    if (date != null) {
      String two(int n) => n.toString().padLeft(2, '0');
      out.write('\n_Subrayados exportados desde GridScan el ${two(date.day)}/${two(date.month)}/${date.year}._\n');
    }
    if (highlights.isEmpty) {
      out.write('\n_Sin subrayados._\n');
      return out.toString();
    }
    final sorted = [...highlights]..sort((a, b) {
        final byPage = a.pageIndex.compareTo(b.pageIndex);
        return byPage != 0 ? byPage : a.start.compareTo(b.start);
      });
    int? page;
    for (final h in sorted) {
      if (h.pageIndex != page) {
        page = h.pageIndex;
        out.write('\n## Página ${page + 1}\n');
      }
      final quote = h.text.trim().split(RegExp(r'\n+')).map((l) => '> ${l.trim()}').join('\n>\n');
      out.write('\n$quote\n');
      if (h.hasNote) out.write('\n**Nota:** ${_inline(h.note!.trim())}\n');
    }
    return out.toString();
  }

  /// Nombre de archivo `.md` para [pdfBaseName].
  static String fileName(String pdfBaseName) {
    final safe = pdfBaseName.replaceAll(RegExp(r'[\\/:*?"<>|]+'), ' ').trim();
    return '${safe.isEmpty ? 'Documento' : safe} - subrayados.md';
  }

  static String _inline(String text) => text.replaceAll(RegExp(r'\s*\n\s*'), ' ');
}
