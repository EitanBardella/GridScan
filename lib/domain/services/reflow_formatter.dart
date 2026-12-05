import 'dart:math' as math;

/// Adapta el texto extraído de una página PDF al ancho del móvil (Modo
/// Lectura): une las líneas cortadas por la maquetación del PDF dentro de
/// cada párrafo y conserva los saltos reales (líneas en blanco, viñetas,
/// títulos cortos y finales de frase en líneas cortas).
abstract final class ReflowFormatter {
  static final _bullet = RegExp(r'^(?:[•·▪◦●○■□\-–—*]|\d{1,3}[.)]|[a-zA-Z][.)])\s');
  static final _sentenceEnd = RegExp(r'''[.!?:;…»"”')\]]$''');
  static final _hyphenBreak = RegExp(r'[A-Za-zÀ-ÿ]-$');
  static final _startsLower = RegExp(r'^[a-zà-ÿ]');
  static final _spaces = RegExp(r'[ \t ]+');

  /// Párrafos de [raw], cada uno en una sola línea.
  static List<String> paragraphs(String raw) {
    final lines = raw
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((l) => l.replaceAll(_spaces, ' ').trim())
        .toList();
    final textLines = lines.where((l) => l.isNotEmpty).toList();
    if (textLines.isEmpty) return const [];

    // Ancho "lleno" de referencia: percentil 80 de las longitudes.
    final lengths = textLines.map((l) => l.length).toList()..sort();
    final full = lengths[math.min(lengths.length - 1, (lengths.length * 0.8).floor())];
    final short = math.max(12, full * 0.7);

    final out = <String>[];
    final current = StringBuffer();
    String? previous;

    void flush() {
      final text = current.toString().trim();
      if (text.isNotEmpty) out.add(text);
      current.clear();
      previous = null;
    }

    for (final line in lines) {
      if (line.isEmpty) {
        flush();
        continue;
      }
      final prev = previous;
      if (prev != null) {
        final breakBefore = _bullet.hasMatch(line) ||
            (prev.length < short && _sentenceEnd.hasMatch(prev)) ||
            // Título corto sin puntuación seguido de texto que empieza en mayúscula.
            (prev.length < full * 0.5 && !_sentenceEnd.hasMatch(prev) && !_startsLower.hasMatch(line) &&
                !prev.endsWith(',') && !_hyphenBreak.hasMatch(prev));
        if (breakBefore) {
          flush();
        } else if (_hyphenBreak.hasMatch(prev) && _startsLower.hasMatch(line)) {
          // "pala-\nbra" → "palabra"
          final text = current.toString();
          current
            ..clear()
            ..write(text.substring(0, text.length - 1));
        } else {
          current.write(' ');
        }
      }
      current.write(line);
      previous = line;
    }
    flush();
    return out;
  }

  /// Texto listo para mostrar: párrafos separados por una línea en blanco.
  static String format(String raw) => paragraphs(raw).join('\n\n');
}
