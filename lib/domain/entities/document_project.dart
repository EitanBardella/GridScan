import 'package:equatable/equatable.dart';

import 'scanned_page.dart';

/// Tipo de documento según el modo de captura (cámara: DNI / Documento / Libro).
enum DocumentKind {
  document('document', 'Documento'),
  idCard('id_card', 'DNI / Tarjeta'),
  book('book', 'Libro'),
  receipt('receipt', 'Recibo');

  const DocumentKind(this.storageKey, this.label);

  final String storageKey;
  final String label;

  static DocumentKind fromStorageKey(String? key) {
    for (final kind in values) {
      if (kind.storageKey == key) return kind;
    }
    return DocumentKind.document;
  }
}

/// Documento escaneado: conjunto ordenado de [ScannedPage]s exportable a PDF.
class DocumentProject extends Equatable {
  const DocumentProject({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.folderId,
    this.kind = DocumentKind.document,
    this.pages = const [],
    this.pdfPath,
    this.pdfSizeBytes,
    this.isSigned = false,
    this.isEncrypted = false,
    this.isFavorite = false,
  });

  final String id;
  final String title;

  /// Carpeta contenedora; `null` = "Sin clasificar".
  final String? folderId;
  final DocumentKind kind;

  /// Páginas ordenadas por [ScannedPage.order].
  final List<ScannedPage> pages;

  /// Último PDF exportado, si existe.
  final String? pdfPath;
  final int? pdfSizeBytes;

  final bool isSigned;
  final bool isEncrypted;
  final bool isFavorite;

  final DateTime createdAt;
  final DateTime updatedAt;

  int get pageCount => pages.length;
  bool get isEmpty => pages.isEmpty;
  bool get isUnfiled => folderId == null;
  bool get hasPdf => pdfPath != null;
  bool get hasOcr => pages.any((p) => p.hasOcr);

  /// Tamaño a mostrar: el PDF exportado o la suma de las páginas.
  int get totalSizeBytes =>
      pdfSizeBytes ?? pages.fold<int>(0,(sum, p) => sum + p.fileSizeBytes);

  /// Miniatura de portada (primera página).
  String? get coverPath {
    if (pages.isEmpty) return null;
    final first = pages.first;
    return first.thumbnailPath ?? first.displayImagePath;
  }

  DocumentProject copyWith({
    String? id,
    String? title,
    String? folderId,
    bool clearFolder = false,
    DocumentKind? kind,
    List<ScannedPage>? pages,
    String? pdfPath,
    int? pdfSizeBytes,
    bool clearPdf = false,
    bool? isSigned,
    bool? isEncrypted,
    bool? isFavorite,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DocumentProject(
      id: id ?? this.id,
      title: title ?? this.title,
      folderId: clearFolder ? null : (folderId ?? this.folderId),
      kind: kind ?? this.kind,
      pages: pages ?? this.pages,
      pdfPath: clearPdf ? null : (pdfPath ?? this.pdfPath),
      pdfSizeBytes: clearPdf ? null : (pdfSizeBytes ?? this.pdfSizeBytes),
      isSigned: isSigned ?? this.isSigned,
      isEncrypted: isEncrypted ?? this.isEncrypted,
      isFavorite: isFavorite ?? this.isFavorite,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        title,
        folderId,
        kind,
        pages,
        pdfPath,
        pdfSizeBytes,
        isSigned,
        isEncrypted,
        isFavorite,
        createdAt,
        updatedAt,
      ];
}
