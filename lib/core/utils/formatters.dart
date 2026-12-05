/// Formateadores de metadatos mostrados en listas de documentos
/// (p. ej. "Hoy, 10:42 • 4 págs • 2.4 MB").
abstract final class Formatters {
  static const String separator = ' • ';

  static const List<String> _months = [
    'ene', 'feb', 'mar', 'abr', 'may', 'jun',
    'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
  ];

  /// 860 KB, 2.4 MB, 1.2 GB…
  static String fileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    const units = ['KB', 'MB', 'GB', 'TB'];
    var size = bytes / 1024;
    var unit = 0;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    final text = size >= 100 || unit == 0
        ? size.round().toString()
        : size.toStringAsFixed(1);
    return '$text ${units[unit]}';
  }

  /// "1 pág" / "4 págs".
  static String pageCount(int count) => count == 1 ? '1 pág' : '$count págs';

  /// "Hoy, 10:42", "Ayer, 18:15", "12 mar" o "12 mar 2024".
  static String relativeDate(DateTime date, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final today = DateTime(reference.year, reference.month, reference.day);
    final day = DateTime(date.year, date.month, date.day);
    final diff = today.difference(day).inDays;

    if (diff == 0) return 'Hoy, ${time(date)}';
    if (diff == 1) return 'Ayer, ${time(date)}';
    final base = '${_two(date.day)} ${_months[date.month - 1]}';
    return date.year == reference.year ? base : '$base ${date.year}';
  }

  static String time(DateTime date) => '${_two(date.hour)}:${_two(date.minute)}';

  /// Nombre automático a partir de un patrón con tokens
  /// `{yyyy} {MM} {dd} {HH} {mm}`.
  static String fileNameFromPattern(String pattern, DateTime date) {
    return pattern
        .replaceAll('{yyyy}', date.year.toString())
        .replaceAll('{MM}', _two(date.month))
        .replaceAll('{dd}', _two(date.day))
        .replaceAll('{HH}', _two(date.hour))
        .replaceAll('{mm}', _two(date.minute));
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
}
