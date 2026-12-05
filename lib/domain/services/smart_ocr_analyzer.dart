/// Tipo de dato detectado en un texto OCR.
enum SmartEntityKind {
  cbu('CBU / CVU'),
  alias('Alias'),
  email('Email'),
  phone('Teléfono'),
  url('Enlace'),
  dueDate('Vencimiento'),
  date('Fecha');

  const SmartEntityKind(this.label);
  final String label;
}

/// Dato accionable encontrado en el texto ("Copiar CBU", "Enviar email"…).
class SmartEntity {
  const SmartEntity(this.kind, this.value, {this.display, this.date, this.verified = false});

  final SmartEntityKind kind;

  /// Valor normalizado (CBU sin espacios, teléfono solo con dígitos y `+`,
  /// URL con esquema, email en minúsculas).
  final String value;

  /// Texto para mostrar si difiere de [value] (p. ej. CBU agrupado).
  final String? display;

  /// Fecha interpretada (vencimientos y fechas).
  final DateTime? date;

  /// CBU con dígitos verificadores correctos.
  final bool verified;

  String get label => display ?? value;

  @override
  bool operator ==(Object other) => other is SmartEntity && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);

  @override
  String toString() => 'SmartEntity(${kind.name}, $value)';
}

/// Analizador ligero por expresiones regulares (sin red, sin ML): detecta
/// CBU/CVU y alias bancarios, emails, teléfonos, URLs y fechas de
/// vencimiento en el texto reconocido por OCR. Pensado para textos
/// argentinos/hispanos, tolerante a los espacios que mete el OCR.
abstract final class SmartOcrAnalyzer {
  static final _email = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
  static final _url = RegExp(r'\b(?:https?://|www\.)[^\s<>"]+', caseSensitive: false);
  // 22 dígitos, admitiendo espacios / guiones entre grupos.
  static final _cbu = RegExp(r'(?<![\d])(?:\d[\s\-]?){21}\d(?![\d])');
  static final _alias = RegExp(
    r'\balias\b\s*(?:cbu|cvu)?\s*[:\-]?\s*([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+){1,3})',
    caseSensitive: false,
  );
  static final _phone = RegExp(r'(?<![\w@.])\+?\(?\d[\d\s().\-]{6,18}\d(?![\w@])');
  static final _date = RegExp(r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2}|\d{4})\b');
  static final _dueKeyword = RegExp(r'venc|vto\.?|vence|pagar antes|fecha l[ií]mite', caseSensitive: false);

  /// Entidades encontradas en [text], sin duplicados y en orden de aparición
  /// dentro de cada tipo.
  static List<SmartEntity> analyze(String text) {
    if (text.trim().isEmpty) return const [];
    final found = <SmartEntity>{};
    final taken = <(int, int)>[]; // rangos ya asignados (CBU, fechas…)
    bool overlaps(int s, int e) => taken.any((r) => s < r.$2 && e > r.$1);

    for (final m in _cbu.allMatches(text)) {
      final digits = m.group(0)!.replaceAll(RegExp(r'\D'), '');
      taken.add((m.start, m.end));
      found.add(SmartEntity(
        SmartEntityKind.cbu,
        digits,
        display: '${digits.substring(0, 8)} ${digits.substring(8)}',
        verified: isValidCbu(digits),
      ));
    }

    for (final m in _alias.allMatches(text)) {
      final alias = m.group(1)!.toUpperCase();
      if (alias.length < 6 || alias.length > 20) continue;
      taken.add((m.start, m.end));
      found.add(SmartEntity(SmartEntityKind.alias, alias));
    }

    for (final m in _email.allMatches(text)) {
      taken.add((m.start, m.end));
      found.add(SmartEntity(SmartEntityKind.email, m.group(0)!.toLowerCase()));
    }

    for (final m in _url.allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      var raw = m.group(0)!.replaceFirst(RegExp(r'[.,;:)\]]+$'), '');
      taken.add((m.start, m.start + raw.length));
      if (!raw.toLowerCase().startsWith('http')) raw = 'https://$raw';
      found.add(SmartEntity(SmartEntityKind.url, raw, display: raw.replaceFirst(RegExp(r'^https?://'), '')));
    }

    for (final m in _date.allMatches(text)) {
      final date = _parseDate(m.group(1)!, m.group(2)!, m.group(3)!);
      if (date == null) continue;
      taken.add((m.start, m.end));
      // "Vencimiento" si la palabra clave aparece en la misma línea, antes.
      final lineStart = text.lastIndexOf('\n', m.start) + 1;
      final before = text.substring(lineStart, m.start);
      final due = _dueKeyword.hasMatch(before);
      found.add(SmartEntity(
        due ? SmartEntityKind.dueDate : SmartEntityKind.date,
        '${_two(date.day)}/${_two(date.month)}/${date.year}',
        date: date,
      ));
    }

    for (final m in _phone.allMatches(text)) {
      if (overlaps(m.start, m.end)) continue;
      final raw = m.group(0)!.trim();
      final digits = raw.replaceAll(RegExp(r'\D'), '');
      // Teléfonos: 8–13 dígitos. Descarta importes ("1.234,56"), DNIs con
      // puntos ("30.123.456") y números de documento pegados.
      if (digits.length < 8 || digits.length > 13) continue;
      if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(raw)) continue;
      final value = raw.startsWith('+') ? '+$digits' : digits;
      found.add(SmartEntity(SmartEntityKind.phone, value, display: raw.replaceAll(RegExp(r'\s+'), ' ')));
    }

    final list = found.toList()..sort((a, b) => a.kind.index.compareTo(b.kind.index));
    return list;
  }

  /// Valida los dos dígitos verificadores de una CBU (bloques 8 + 14).
  static bool isValidCbu(String digits) {
    if (!RegExp(r'^\d{22}$').hasMatch(digits)) return false;
    int check(String block, List<int> weights) {
      var sum = 0;
      for (var i = 0; i < block.length; i++) {
        sum += int.parse(block[i]) * weights[i % weights.length];
      }
      return (10 - sum % 10) % 10;
    }

    // Pesos 7-1-3-9 desde la derecha, alineados al inicio de cada bloque.
    const w1 = [7, 1, 3, 9, 7, 1, 3];
    const w2 = [3, 9, 7, 1, 3, 9, 7, 1, 3, 9, 7, 1, 3];
    final ok1 = check(digits.substring(0, 7), w1) == int.parse(digits[7]);
    final ok2 = check(digits.substring(8, 21), w2) == int.parse(digits[21]);
    return ok1 && ok2;
  }

  /// Número para enlaces de WhatsApp (`wa.me`): solo dígitos, con prefijo
  /// de país. Los números argentinos sin `+54` se completan con `549`.
  static String whatsappNumber(String phone) {
    var digits = phone.replaceAll(RegExp(r'\D'), '');
    if (phone.startsWith('+')) return digits;
    if (digits.startsWith('0')) digits = digits.substring(1);
    if (digits.startsWith('54')) return digits;
    // Quita el "15" de celulares locales (11 15 1234-5678 → 11 1234-5678).
    final local = RegExp(r'^(\d{2,4})15(\d{6,8})$').firstMatch(digits);
    if (local != null && (local.group(1)!.length + local.group(2)!.length) == 10) {
      digits = '${local.group(1)}${local.group(2)}';
    }
    return '549$digits';
  }

  static DateTime? _parseDate(String d, String m, String y) {
    final day = int.parse(d), month = int.parse(m);
    var year = int.parse(y);
    if (y.length == 2) year += 2000;
    if (month < 1 || month > 12 || day < 1 || day > 31 || year < 1990 || year > 2100) return null;
    final date = DateTime(year, month, day);
    return date.month == month ? date : null; // descarta 31/02
  }

  static String _two(int v) => v.toString().padLeft(2, '0');
}
