import 'package:equatable/equatable.dart';

import 'pdf_page_size.dart';
import 'scan_filter_type.dart';

/// Preferencias de usuario (pantalla Ajustes).
class AppSettings extends Equatable {
  const AppSettings({
    this.autoEdgeDetection = true,
    this.watermark = false,
    this.biometricLock = true,
    this.cloudSync = false,
    this.defaultFilter = ScanFilterType.defaultFilter,
    this.defaultPageSize = PdfPageSize.auto,
    this.fileNamePrefix = defaultFileNamePrefix,
  });

  static const String defaultFileNamePrefix = 'GridScan_';

  /// Longitud máxima del prefijo de nombre automático.
  static const int maxPrefixLength = 24;

  final bool autoEdgeDetection;
  final bool watermark;
  final bool biometricLock;
  final bool cloudSync;

  /// Filtro aplicado a las páginas recién escaneadas.
  final ScanFilterType defaultFilter;

  /// Tamaño de hoja inicial en "Exportar PDF".
  final PdfPageSize defaultPageSize;

  /// Prefijo del título de los escaneos nuevos (`GridScan_2026-03-14_1030`).
  final String fileNamePrefix;

  /// Título de un escaneo creado en [date]: `{prefijo}AAAA-MM-DD_HHmm`.
  String newDocumentTitle(DateTime date) {
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${date.year}-${two(date.month)}-${two(date.day)}_${two(date.hour)}${two(date.minute)}';
    return '${sanitizePrefix(fileNamePrefix)}$stamp';
  }

  /// Quita caracteres no válidos en nombres de archivo y limita la longitud.
  /// Devuelve el prefijo limpio (puede quedar vacío).
  static String sanitizePrefix(String raw) {
    var s = raw.replaceAll(RegExp(r'[\\/:*?"<>|{}\x00-\x1F]'), '').replaceAll(RegExp(r'\s+'), ' ').trimLeft();
    if (s.length > maxPrefixLength) s = s.substring(0, maxPrefixLength);
    return s;
  }

  AppSettings copyWith({
    bool? autoEdgeDetection,
    bool? watermark,
    bool? biometricLock,
    bool? cloudSync,
    ScanFilterType? defaultFilter,
    PdfPageSize? defaultPageSize,
    String? fileNamePrefix,
  }) =>
      AppSettings(
        autoEdgeDetection: autoEdgeDetection ?? this.autoEdgeDetection,
        watermark: watermark ?? this.watermark,
        biometricLock: biometricLock ?? this.biometricLock,
        cloudSync: cloudSync ?? this.cloudSync,
        defaultFilter: defaultFilter ?? this.defaultFilter,
        defaultPageSize: defaultPageSize ?? this.defaultPageSize,
        fileNamePrefix: fileNamePrefix ?? this.fileNamePrefix,
      );

  @override
  List<Object?> get props =>
      [autoEdgeDetection, watermark, biometricLock, cloudSync, defaultFilter, defaultPageSize, fileNamePrefix];
}
