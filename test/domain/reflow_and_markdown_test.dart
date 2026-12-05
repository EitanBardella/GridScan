import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/domain/domain.dart';

PdfHighlight _h(int page, int start, String text, {String? note}) => PdfHighlight(
      id: '$page-$start',
      pdfKey: 'k',
      pdfName: 'Contrato',
      pageIndex: page,
      start: start,
      end: start + text.length,
      text: text,
      note: note,
      createdAt: DateTime(2026, 11, 27),
    );

void main() {
  group('ReflowFormatter', () {
    test('une las líneas cortadas por la maquetación dentro de un párrafo', () {
      const raw = 'El arrendatario se compromete a pagar la renta\r\n'
          'mensual dentro de los primeros cinco días de cada\r\n'
          'mes en el domicilio del arrendador.\r\n'
          '\r\n'
          'La falta de pago de dos mensualidades dará lugar\r\n'
          'a la rescisión del contrato.';
      expect(ReflowFormatter.paragraphs(raw), [
        'El arrendatario se compromete a pagar la renta mensual dentro de los primeros cinco días de cada '
            'mes en el domicilio del arrendador.',
        'La falta de pago de dos mensualidades dará lugar a la rescisión del contrato.',
      ]);
    });

    test('repara palabras partidas con guion al final de línea', () {
      const raw = 'Este documento describe el procedi-\nmiento completo de alta del servicio contratado.';
      expect(ReflowFormatter.format(raw), 'Este documento describe el procedimiento completo de alta del servicio contratado.');
    });

    test('respeta viñetas, títulos y finales de frase en líneas cortas', () {
      const raw = 'CLÁUSULAS\n'
          'Las partes acuerdan las siguientes condiciones para el\n'
          'presente contrato de alquiler de vivienda habitual.\n'
          '• Duración de doce meses prorrogables.\n'
          '• Fianza de dos mensualidades.\n'
          '1. Primera cláusula con texto largo que ocupa casi\n'
          'toda la línea del original.\n'
          'Fin.\n'
          'Firmado en Madrid.';
      expect(ReflowFormatter.paragraphs(raw), [
        'CLÁUSULAS',
        'Las partes acuerdan las siguientes condiciones para el presente contrato de alquiler de vivienda habitual.',
        '• Duración de doce meses prorrogables.',
        '• Fianza de dos mensualidades.',
        '1. Primera cláusula con texto largo que ocupa casi toda la línea del original.',
        'Fin.',
        'Firmado en Madrid.',
      ]);
    });

    test('colapsa espacios y devuelve vacío si no hay texto', () {
      expect(ReflowFormatter.format('  hola    mundo  '), 'hola mundo');
      expect(ReflowFormatter.format(' \r\n \n'), isEmpty);
      expect(ReflowFormatter.paragraphs(''), isEmpty);
    });
  });

  group('HighlightsMarkdown', () {
    test('agrupa por página con # Título y ## Página X, ordenado', () {
      final md = HighlightsMarkdown.build('Contrato de alquiler', [
        _h(2, 40, 'Fianza de dos mensualidades', note: 'Revisar con\nel abogado'),
        _h(0, 120, 'segunda frase'),
        _h(0, 10, 'primera frase'),
      ]);
      expect(
        md,
        '# Contrato de alquiler\n'
        '\n## Página 1\n'
        '\n> primera frase\n'
        '\n> segunda frase\n'
        '\n## Página 3\n'
        '\n> Fianza de dos mensualidades\n'
        '\n**Nota:** Revisar con el abogado\n',
      );
    });

    test('incluye la fecha de exportación y avisa si no hay subrayados', () {
      final md = HighlightsMarkdown.build('Libro', const [], exportedAt: DateTime(2026, 3, 5));
      expect(md, startsWith('# Libro\n'));
      expect(md, contains('05/03/2026'));
      expect(md, contains('_Sin subrayados._'));
    });

    test('las citas de varios párrafos mantienen el bloque', () {
      final md = HighlightsMarkdown.build('X', [_h(0, 0, 'uno\n\ndos')]);
      expect(md, contains('> uno\n>\n> dos'));
    });

    test('nombre de archivo seguro', () {
      expect(HighlightsMarkdown.fileName('Informe: Q3/2026'), 'Informe  Q3 2026 - subrayados.md');
      expect(HighlightsMarkdown.fileName('  '), 'Documento - subrayados.md');
    });
  });
}
