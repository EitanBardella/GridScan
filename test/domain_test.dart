import 'package:flutter_test/flutter_test.dart';
import 'package:gridscan/core/errors/failures.dart';
import 'package:gridscan/core/errors/result.dart';
import 'package:gridscan/core/utils/formatters.dart';
import 'package:gridscan/domain/domain.dart';

void main() {
  final now = DateTime(2026, 3, 14, 10, 42);

  ScannedPage page(int order, {int size = 1000, String? ocr}) => ScannedPage(
        id: 'p$order',
        documentId: 'd1',
        order: order,
        originalImagePath: '/tmp/p$order.jpg',
        createdAt: now,
        fileSizeBytes: size,
        ocrText: ocr,
      );

  group('DocumentProject', () {
    test('agrega páginas, tamaño, OCR y portada', () {
      final doc = DocumentProject(
        id: 'd1',
        title: 'Contrato',
        createdAt: now,
        updatedAt: now,
        pages: [page(0, size: 1500), page(1, size: 500, ocr: 'Hola')],
      );

      expect(doc.pageCount, 2);
      expect(doc.totalSizeBytes, 2000);
      expect(doc.hasOcr, isTrue);
      expect(doc.coverPath, '/tmp/p0.jpg');
      expect(doc.isUnfiled, isTrue);
    });

    test('copyWith limpia carpeta y conserva igualdad por valor', () {
      final doc = DocumentProject(
        id: 'd1',
        title: 'A',
        folderId: 'f1',
        createdAt: now,
        updatedAt: now,
      );
      expect(doc.copyWith(clearFolder: true).folderId, isNull);
      expect(doc.copyWith(), equals(doc));
    });
  });

  test('ScanFilterType se resuelve desde su clave persistida', () {
    expect(ScanFilterType.fromStorageKey('black_white'),
        ScanFilterType.blackAndWhite);
    expect(ScanFilterType.fromStorageKey('desconocido'),
        ScanFilterType.magicColor);
  });

  test('Result.fold / map', () {
    const Result<int> ok = Success(2);
    const Result<int> ko = Failed(NotFoundFailure());
    expect(ok.map((v) => v * 2).valueOrNull, 4);
    expect(ko.fold((f) => f.message, (v) => '$v'), 'El elemento no existe.');
  });

  group('Formatters', () {
    test('fileSize', () {
      expect(Formatters.fileSize(860 * 1024), '860 KB');
      expect(Formatters.fileSize((2.4 * 1024 * 1024).round()), '2.4 MB');
    });

    test('relativeDate', () {
      expect(Formatters.relativeDate(now, now: now), 'Hoy, 10:42');
      expect(
        Formatters.relativeDate(DateTime(2026, 3, 13, 18, 15), now: now),
        'Ayer, 18:15',
      );
      expect(Formatters.relativeDate(DateTime(2026, 3, 9), now: now), '09 mar');
    });
  });
}
