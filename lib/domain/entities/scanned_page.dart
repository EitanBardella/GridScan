import 'package:equatable/equatable.dart';

import 'scan_filter_type.dart';

/// Esquina del recorte en coordenadas normalizadas (0–1) de la imagen original.
///
/// Se usa en lugar de `Offset` para mantener `domain/` libre de Flutter.
class CropPoint extends Equatable {
  const CropPoint(this.x, this.y)
      : assert(x >= 0 && x <= 1),
        assert(y >= 0 && y <= 1);

  final double x;
  final double y;

  @override
  List<Object?> get props => [x, y];
}

/// Página individual dentro de un [DocumentProject].
class ScannedPage extends Equatable {
  const ScannedPage({
    required this.id,
    required this.documentId,
    required this.order,
    required this.originalImagePath,
    required this.createdAt,
    this.croppedImagePath,
    this.processedImagePath,
    this.thumbnailPath,
    this.filter = ScanFilterType.defaultFilter,
    this.rotationQuarterTurns = 0,
    this.cropCorners,
    this.ocrText,
    this.widthPx,
    this.heightPx,
    this.fileSizeBytes = 0,
    this.brightness = 0,
    this.contrast = 0,
  })  : assert(order >= 0),
        assert(rotationQuarterTurns >= 0 && rotationQuarterTurns < 4);

  final String id;
  final String documentId;

  /// Posición (base 0) dentro del documento.
  final int order;

  /// Captura sin procesar (fuente para volver a aplicar filtros o recortes).
  final String originalImagePath;

  /// Recorte manual persistido (base para los filtros). Nunca sustituye a
  /// [originalImagePath], que se conserva intacto.
  final String? croppedImagePath;

  /// Imagen final con recorte, rotación y filtro aplicados.
  final String? processedImagePath;
  final String? thumbnailPath;

  final ScanFilterType filter;

  /// Rotación en múltiplos de 90° (0–3).
  final int rotationQuarterTurns;

  /// Cuadrilátero de recorte (sup-izq, sup-der, inf-der, inf-izq) o `null`
  /// si se usa la imagen completa.
  final List<CropPoint>? cropCorners;

  /// Texto reconocido por OCR, si se ha extraído.
  final String? ocrText;

  final int? widthPx;
  final int? heightPx;
  final int fileSizeBytes;

  /// Ajustes manuales (−100…100) aplicados tras el filtro.
  final int brightness;
  final int contrast;

  final DateTime createdAt;

  bool get hasAdjustments => brightness != 0 || contrast != 0;

  /// Imagen que debe mostrarse/exportarse.
  String get displayImagePath =>
      processedImagePath ?? croppedImagePath ?? originalImagePath;

  /// Imagen de partida para filtros y rotación (recorte manual u original).
  String get sourceImagePath => croppedImagePath ?? originalImagePath;

  /// Todos los archivos en disco asociados a la página.
  List<String> get filePaths => [
        originalImagePath,
        ?croppedImagePath,
        ?processedImagePath,
        ?thumbnailPath,
      ];

  bool get hasOcr => ocrText != null && ocrText!.trim().isNotEmpty;

  ScannedPage copyWith({
    String? id,
    String? documentId,
    int? order,
    String? originalImagePath,
    String? croppedImagePath,
    bool clearCroppedImage = false,
    String? processedImagePath,
    bool clearProcessedImage = false,
    String? thumbnailPath,
    ScanFilterType? filter,
    int? rotationQuarterTurns,
    List<CropPoint>? cropCorners,
    bool clearCropCorners = false,
    String? ocrText,
    bool clearOcrText = false,
    int? widthPx,
    int? heightPx,
    int? fileSizeBytes,
    int? brightness,
    int? contrast,
    DateTime? createdAt,
  }) {
    return ScannedPage(
      id: id ?? this.id,
      documentId: documentId ?? this.documentId,
      order: order ?? this.order,
      originalImagePath: originalImagePath ?? this.originalImagePath,
      croppedImagePath:
          clearCroppedImage ? null : (croppedImagePath ?? this.croppedImagePath),
      processedImagePath: clearProcessedImage
          ? null
          : (processedImagePath ?? this.processedImagePath),
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      filter: filter ?? this.filter,
      rotationQuarterTurns: rotationQuarterTurns ?? this.rotationQuarterTurns,
      cropCorners: clearCropCorners ? null : (cropCorners ?? this.cropCorners),
      ocrText: clearOcrText ? null : (ocrText ?? this.ocrText),
      widthPx: widthPx ?? this.widthPx,
      heightPx: heightPx ?? this.heightPx,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        documentId,
        order,
        originalImagePath,
        croppedImagePath,
        processedImagePath,
        thumbnailPath,
        filter,
        rotationQuarterTurns,
        cropCorners,
        ocrText,
        widthPx,
        heightPx,
        fileSizeBytes,
        brightness,
        contrast,
        createdAt,
      ];
}
