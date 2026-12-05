import 'package:equatable/equatable.dart';

/// Icono de carpeta (pantalla Archivos → "Carpetas Clave").
///
/// Se guarda como clave semántica; `presentation/` la traduce a un `IconData`.
enum FolderIcon {
  folder('folder'),
  school('school'),
  receipt('receipt'),
  personal('personal'),
  legal('legal'),
  work('work');

  const FolderIcon(this.storageKey);

  final String storageKey;

  static FolderIcon fromStorageKey(String? key) {
    for (final icon in values) {
      if (icon.storageKey == key) return icon;
    }
    return FolderIcon.folder;
  }
}

/// Carpeta para organizar [DocumentProject]s. Admite anidamiento vía [parentId].
class DocumentFolder extends Equatable {
  const DocumentFolder({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.parentId,
    this.icon = FolderIcon.folder,
    this.colorValue,
    this.isLocked = false,
    this.documentCount = 0,
    this.totalSizeBytes = 0,
  });

  final String id;
  final String name;
  final String? parentId;
  final FolderIcon icon;

  /// Color de acento ARGB (p. ej. 0xFF2563EB); `null` = color por defecto.
  final int? colorValue;

  /// Protegida con huella / credencial del dispositivo: pide autenticación
  /// antes de abrirla y oculta sus miniaturas.
  final bool isLocked;

  /// Estadísticas agregadas calculadas por el repositorio (no persistidas).
  final int documentCount;
  final int totalSizeBytes;

  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isRoot => parentId == null;

  DocumentFolder copyWith({
    String? id,
    String? name,
    String? parentId,
    bool clearParent = false,
    FolderIcon? icon,
    int? colorValue,
    bool? isLocked,
    int? documentCount,
    int? totalSizeBytes,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DocumentFolder(
      id: id ?? this.id,
      name: name ?? this.name,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      icon: icon ?? this.icon,
      colorValue: colorValue ?? this.colorValue,
      isLocked: isLocked ?? this.isLocked,
      documentCount: documentCount ?? this.documentCount,
      totalSizeBytes: totalSizeBytes ?? this.totalSizeBytes,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        name,
        parentId,
        icon,
        colorValue,
        isLocked,
        documentCount,
        totalSizeBytes,
        createdAt,
        updatedAt,
      ];
}
