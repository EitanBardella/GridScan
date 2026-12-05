import 'dart:isolate';

import '../../core/errors/result.dart';
import '../../core/utils/id_generator.dart';
import '../../domain/domain.dart';
import '../datasources/file_storage_service.dart';
import '../datasources/local_database_service.dart';
import '../repositories/document_repository_impl.dart';
import '../repositories/folder_repository_impl.dart';
import 'placeholder_page_renderer.dart';

/// Carga datos de ejemplo (los de `design_refs`) en base de datos y disco
/// para probar la UI sin escanear nada.
///
/// Las imágenes de página se generan proceduralmente (hoja blanca con
/// "líneas de texto"), así que no hace falta empaquetar assets.
class SeedDataService {
  SeedDataService({
    required LocalDatabaseService database,
    required FileStorageService storage,
    DateTime Function()? clock,
  })  : _storage = storage,
        _clock = clock ?? DateTime.now {
    // Repositorios propios con reloj controlable para fechar cada documento.
    _documents = DocumentRepositoryImpl(
      database: database,
      storage: storage,
      clock: () => _stamp,
    );
    _folders = FolderRepositoryImpl(
      database: database,
      storage: storage,
      clock: () => _stamp,
    );
  }

  final FileStorageService _storage;
  final DateTime Function() _clock;
  late final DocumentRepositoryImpl _documents;
  late final FolderRepositoryImpl _folders;
  DateTime _stamp = DateTime.now();

  /// Inserta los datos de ejemplo solo si no hay documentos.
  /// Devuelve `true` si se sembró.
  Future<bool> seedIfEmpty() async {
    final existing = _unwrap(await _documents.getDocuments());
    if (existing.isNotEmpty) return false;
    await seed();
    return true;
  }

  /// Inserta siempre el conjunto de ejemplo (puede duplicar si ya existe).
  Future<void> seed() async {
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    DateTime at(int daysAgo, int hour, int minute) =>
        today.subtract(Duration(days: daysAgo)).add(
              Duration(hours: hour, minutes: minute),
            );

    _stamp = at(40, 9, 0);
    final universidad = await _folder('Universidad', FolderIcon.school);
    final facturas = await _folder('Facturas', FolderIcon.receipt);
    final personal = await _folder('Personal', FolderIcon.personal);
    final tramites = await _folder('Trámites', FolderIcon.legal);

    final specs = <_DocSpec>[
      _DocSpec('Certificado Empadronamiento', 1, at(30, 12, 5),
          folderId: tramites.id, isSigned: true),
      _DocSpec('Notas_Reunion_Abril', 4, at(16, 17, 30)),
      _DocSpec('Recibo_Supermercado', 1, at(14, 20, 12),
          kind: DocumentKind.receipt,
          ocr: 'SUPERMERCADO CENTRAL\nLeche 1,20\nPan 0,95\nTOTAL 23,40 EUR'),
      _DocSpec('DNI Anverso y Reverso', 2, at(5, 11, 20),
          folderId: personal.id, kind: DocumentKind.idCard, isEncrypted: true),
      _DocSpec('Apuntes Biología Cap. 4', 8, at(2, 16, 45),
          folderId: universidad.id, kind: DocumentKind.book),
      _DocSpec('Factura Electricidad Marzo', 2, at(1, 18, 15),
          folderId: facturas.id,
          ocr: 'Factura de electricidad\nPeriodo: marzo\nImporte total: 64,18 EUR'),
      _DocSpec('Contrato de Alquiler 2025', 4, at(0, 10, 42),
          folderId: personal.id, isSigned: true),
    ];

    for (final spec in specs) {
      await _createDocument(spec);
    }
  }

  Future<DocumentFolder> _folder(String name, FolderIcon icon) async =>
      _unwrap(await _folders.createFolder(name: name, icon: icon));

  Future<void> _createDocument(_DocSpec spec) async {
    _stamp = spec.date;
    final docId = IdGenerator.newId();
    final pages = <ScannedPage>[];

    for (var i = 0; i < spec.pages; i++) {
      final pageId = IdGenerator.newId();
      final bytes = await Isolate.run(
        () => PlaceholderPageRenderer.render(
          seed: docId.hashCode + i,
          isIdCard: spec.kind == DocumentKind.idCard,
        ),
      );
      final original = await _storage.saveOriginalImage(
        documentId: docId,
        pageId: pageId,
        bytes: bytes,
      );
      final thumb = await _storage.generateThumbnail(
        documentId: docId,
        pageId: pageId,
        sourcePath: original,
      );
      pages.add(
        ScannedPage(
          id: pageId,
          documentId: docId,
          order: i,
          originalImagePath: original,
          thumbnailPath: thumb,
          createdAt: spec.date,
          ocrText: i == 0 ? spec.ocr : null,
          widthPx: spec.kind == DocumentKind.idCard
              ? PlaceholderPageRenderer.idWidth
              : PlaceholderPageRenderer.pageWidth,
          heightPx: spec.kind == DocumentKind.idCard
              ? PlaceholderPageRenderer.idHeight
              : PlaceholderPageRenderer.pageHeight,
        ),
      );
    }

    _unwrap(
      await _documents.saveDocument(
        DocumentProject(
          id: docId,
          title: spec.title,
          folderId: spec.folderId,
          kind: spec.kind,
          pages: pages,
          isSigned: spec.isSigned,
          isEncrypted: spec.isEncrypted,
          createdAt: spec.date,
          updatedAt: spec.date,
        ),
      ),
    );
  }

  static T _unwrap<T>(Result<T> result) => switch (result) {
        Success(:final value) => value,
        Failed(:final failure) => throw StateError('Seed falló: ${failure.message}'),
      };
}

class _DocSpec {
  const _DocSpec(
    this.title,
    this.pages,
    this.date, {
    this.folderId,
    this.kind = DocumentKind.document,
    this.isSigned = false,
    this.isEncrypted = false,
    this.ocr,
  });

  final String title;
  final int pages;
  final DateTime date;
  final String? folderId;
  final DocumentKind kind;
  final bool isSigned;
  final bool isEncrypted;
  final String? ocr;
}
