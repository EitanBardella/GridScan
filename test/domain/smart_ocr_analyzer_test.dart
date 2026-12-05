import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/domain/domain.dart';

/// CBU válida construida con el algoritmo de dígitos verificadores.
String validCbu() {
  int check(String block, List<int> w) {
    var sum = 0;
    for (var i = 0; i < block.length; i++) {
      sum += int.parse(block[i]) * w[i % w.length];
    }
    return (10 - sum % 10) % 10;
  }

  const bank = '2850590', account = '4009041813520';
  final d1 = check(bank, const [7, 1, 3, 9, 7, 1, 3]);
  final d2 = check(account, const [3, 9, 7, 1, 3, 9, 7, 1, 3, 9, 7, 1, 3]);
  return '$bank$d1$account$d2';
}

List<SmartEntity> of(String text, SmartEntityKind kind) =>
    SmartOcrAnalyzer.analyze(text).where((e) => e.kind == kind).toList();

void main() {
  test('CBU de 22 dígitos, aunque el OCR la parta con espacios o guiones', () {
    final cbu = validCbu();
    final spaced = '${cbu.substring(0, 4)} ${cbu.substring(4, 8)}-${cbu.substring(8, 15)} ${cbu.substring(15)}';
    final found = of('Transferir a CBU: $spaced\nGracias', SmartEntityKind.cbu);
    expect(found, hasLength(1));
    expect(found.single.value, cbu);
    expect(found.single.verified, isTrue);
    expect(SmartOcrAnalyzer.isValidCbu(cbu), isTrue);
    // Un dígito cambiado invalida el verificador (pero se sigue ofreciendo copiar).
    final wrong = '${cbu.substring(0, 21)}${(int.parse(cbu[21]) + 1) % 10}';
    expect(SmartOcrAnalyzer.isValidCbu(wrong), isFalse);
    expect(of('CVU $wrong', SmartEntityKind.cbu).single.verified, isFalse);
    // 21 o 23 dígitos no son CBU.
    expect(of('N° ${cbu.substring(1)}', SmartEntityKind.cbu), isEmpty);
    expect(of('N° ${cbu}9', SmartEntityKind.cbu), isEmpty);
  });

  test('alias bancario tras la palabra "alias"', () {
    expect(of('Alias: CASA.PERRO.LUNA', SmartEntityKind.alias).single.value, 'CASA.PERRO.LUNA');
    expect(of('alias cbu mi.alias.mp', SmartEntityKind.alias).single.value, 'MI.ALIAS.MP');
    expect(of('sin alias aqui', SmartEntityKind.alias), isEmpty);
  });

  test('emails y URLs', () {
    const text = 'Escribinos a Facturacion@Empresa.com.ar o visitá www.empresa.com.ar/pagos. '
        'También https://afip.gob.ar/turnos?x=1';
    expect(of(text, SmartEntityKind.email).single.value, 'facturacion@empresa.com.ar');
    final urls = of(text, SmartEntityKind.url).map((e) => e.value).toList();
    expect(urls, ['https://www.empresa.com.ar/pagos', 'https://afip.gob.ar/turnos?x=1']);
  });

  test('teléfonos, sin confundir importes, DNIs ni la CBU', () {
    final text = 'Tel: +54 9 11 4567-8901\nCel. (0351) 15-555-1234\n'
        'Total \$ 1.234.567,89\nDNI 30.123.456\nCBU ${validCbu()}';
    final phones = of(text, SmartEntityKind.phone).map((e) => e.value).toList();
    expect(phones, ['+5491145678901', '0351155551234']);
  });

  test('WhatsApp: completa el prefijo argentino y quita el 15', () {
    expect(SmartOcrAnalyzer.whatsappNumber('+5491145678901'), '5491145678901');
    expect(SmartOcrAnalyzer.whatsappNumber('011 15 4567-8901'), '5491145678901');
    expect(SmartOcrAnalyzer.whatsappNumber('1145678901'), '5491145678901');
  });

  test('fechas: "vencimiento" solo si la palabra clave está en la línea', () {
    const text = 'Emitida 01/03/2026\n1er Vencimiento: 15/04/2026\nVto. 2º 30-04-26\nFecha 31/02/2026';
    final due = of(text, SmartEntityKind.dueDate);
    expect(due.map((e) => e.value), ['15/04/2026', '30/04/2026']);
    expect(due.first.date, DateTime(2026, 4, 15));
    expect(of(text, SmartEntityKind.date).map((e) => e.value), ['01/03/2026'], reason: '31/02 no existe');
  });

  test('texto vacío o sin datos no produce acciones', () {
    expect(SmartOcrAnalyzer.analyze(''), isEmpty);
    expect(SmartOcrAnalyzer.analyze('Contrato de locación entre las partes.'), isEmpty);
  });
}
