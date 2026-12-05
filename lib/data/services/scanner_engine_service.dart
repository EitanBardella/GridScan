import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/errors/exceptions.dart';
import '../../core/theme/app_colors.dart';
import 'placeholder_page_renderer.dart';

/// Imagen recién capturada o importada, aún sin guardar en el almacenamiento
/// de la app: un archivo temporal del plugin o bytes en memoria (simulación).
class CapturedFrame {
  const CapturedFrame.file(String this.path, {this.fromScanner = false}) : bytes = null;
  const CapturedFrame.memory(Uint8List this.bytes, {this.fromScanner = false}) : path = null;

  final String? path;
  final Uint8List? bytes;

  /// Viene del escáner nativo: el usuario ya revisó recorte y mejora allí,
  /// así que se guarda tal cual (filtro "Original").
  final bool fromScanner;

  Future<Uint8List> read() async => bytes ?? await File(path!).readAsBytes();
}

/// Petición de escaneo derivada del modo de la cámara.
class ScanRequest {
  const ScanRequest({required this.maxPages, this.isIdCard = false});

  /// Páginas máximas en una sesión del escáner nativo.
  final int maxPages;

  /// Tarjeta ID-1: el simulador genera páginas apaisadas.
  final bool isIdCard;
}

// -----------------------------------------------------------------------------
// Puertos hacia los plugins (inyectables en tests)
// -----------------------------------------------------------------------------

/// Escáner de documentos nativo con detección de bordes y perspectiva.
abstract interface class NativeDocumentScanner {
  /// Rutas de las páginas escaneadas, o `null` si el usuario cancela.
  Future<List<String>?> scan({required int maxPages});
}

/// Selector de imágenes de la galería.
abstract interface class GalleryImagePicker {
  Future<List<String>> pickImages({int? limit});
}

/// Cámara del sistema: una foto sin detección de bordes (respaldo del escáner).
abstract interface class SystemCamera {
  /// Ruta de la foto tomada, o `null` si el usuario cancela.
  Future<String?> takePhoto();
}

/// Recortador manual (devuelve la ruta del recorte o `null` si se cancela).
abstract interface class ManualCropper {
  Future<String?> crop(String sourcePath);
}

/// ML Kit Document Scanner (Android) / VisionKit (iOS).
class CunningNativeScanner implements NativeDocumentScanner {
  const CunningNativeScanner();

  @override
  Future<List<String>?> scan({required int maxPages}) async {
    final result = await CunningDocumentScanner.scanDocuments(
      noOfPages: maxPages,
      scannerSource: ScannerSource.camera,
      // Modo básico: la revisión de ML Kit (pantalla de Google, no
      // personalizable) se reduce a confirmar el recorte; filtros, giro,
      // OCR y firma se hacen en el editor propio de GridScan.
      androidScannerMode: AndroidScannerMode.base,
    );
    return result?.images;
  }
}

/// Galería del sistema (Photo Picker en Android 13+, PHPicker en iOS).
class ImagePickerGallery implements GalleryImagePicker {
  ImagePickerGallery([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<List<String>> pickImages({int? limit}) async {
    final files = await _picker.pickMultiImage(imageQuality: 95, limit: limit);
    return [for (final f in files) f.path];
  }
}

/// Cámara del sistema vía image_picker (`ImageSource.camera`).
class ImagePickerCamera implements SystemCamera {
  ImagePickerCamera([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<String?> takePhoto() async {
    final file = await _picker.pickImage(source: ImageSource.camera, imageQuality: 95);
    return file?.path;
  }
}

/// uCrop (Android) / TOCropViewController (iOS) con la paleta de la app.
class ImageCropperAdapter implements ManualCropper {
  const ImageCropperAdapter();

  @override
  Future<String?> crop(String sourcePath) async {
    final cropped = await ImageCropper().cropImage(
      sourcePath: sourcePath,
      compressQuality: 95,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Recortar página',
          toolbarColor: AppColors.scannerBackground,
          toolbarWidgetColor: AppColors.scannerOnSurface,
          backgroundColor: AppColors.scannerBackground,
          activeControlsWidgetColor: AppColors.brandBlue,
          cropFrameColor: AppColors.edgeDetection,
          cropGridColor: AppColors.edgeDetection.withValues(alpha: 0.5),
          statusBarLight: false,
          freeStyleCropEnabled: true,
          lockAspectRatio: false,
          initAspectRatio: CropAspectRatioPreset.original,
          aspectRatioPresets: const [
            CropAspectRatioPreset.original,
            CropAspectRatioPreset.ratio4x3,
            CropAspectRatioPreset.square,
          ],
        ),
        IOSUiSettings(
          title: 'Recortar página',
          doneButtonTitle: 'Listo',
          cancelButtonTitle: 'Cancelar',
          aspectRatioLockEnabled: false,
          resetAspectRatioEnabled: true,
        ),
      ],
    );
    return cropped?.path;
  }
}

// -----------------------------------------------------------------------------
// Servicio
// -----------------------------------------------------------------------------

/// Motor de captura: escáner nativo, importación desde galería y una
/// simulación segura cuando no hay cámara (tests, escritorio).
class ScannerEngineService {
  ScannerEngineService({
    NativeDocumentScanner? nativeScanner,
    GalleryImagePicker? gallery,
    ManualCropper? cropper,
    SystemCamera? systemCamera,
    int Function()? seed,
  })  : _native = nativeScanner,
        _gallery = gallery,
        _cropper = cropper,
        _camera = systemCamera,
        _seed = seed ?? (() => DateTime.now().microsecondsSinceEpoch);

  /// Plugins reales en Android/iOS; simulación en el resto de plataformas.
  factory ScannerEngineService.platformDefault() {
    final mobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    final picker = mobile ? ImagePicker() : null;
    return ScannerEngineService(
      nativeScanner: mobile ? const CunningNativeScanner() : null,
      gallery: picker == null ? null : ImagePickerGallery(picker),
      cropper: mobile ? const ImageCropperAdapter() : null,
      systemCamera: picker == null ? null : ImagePickerCamera(picker),
    );
  }

  final NativeDocumentScanner? _native;
  final GalleryImagePicker? _gallery;
  final ManualCropper? _cropper;
  final SystemCamera? _camera;
  final int Function() _seed;

  /// Detalle técnico del último fallo del escáner nativo (diagnóstico).
  String? lastScannerError;

  /// `true` si la captura abre el escáner real del sistema.
  bool get hasNativeScanner => _native != null;
  bool get hasGallery => _gallery != null;
  bool get canCropManually => _cropper != null;

  /// Escanea según [request]. Lista vacía si el usuario cancela.
  ///
  /// Sin escáner nativo genera **una** página sintética por llamada (cada
  /// disparo del obturador simulado equivale a una captura).
  Future<List<CapturedFrame>> scan(ScanRequest request) async {
    final native = _native;
    if (native == null) return [await _placeholder(isIdCard: request.isIdCard)];
    final List<String>? paths;
    try {
      paths = await _guardPlugin(() => native.scan(maxPages: request.maxPages));
    } on ScannerException catch (e) {
      // ML Kit Document Scanner no disponible (sin Play services, módulo sin
      // descargar, actividad que no arranca…): foto con la cámara del sistema.
      final camera = _camera;
      if (camera == null || _isBusy(e.cause)) rethrow;
      debugPrint('[scanner] escáner nativo falló, usando cámara del sistema: ${e.cause}');
      final photo = await _guardPlugin(camera.takePhoto);
      return [if (photo != null) CapturedFrame.file(photo)];
    }
    lastScannerError = null;
    return [for (final p in paths ?? const <String>[]) CapturedFrame.file(p, fromScanner: true)];
  }

  /// Ya hay un escaneo en curso: reintentar con otra cámara no tiene sentido.
  static bool _isBusy(Object? cause) =>
      cause is CunningDocumentScannerException && cause.code == 'ALREADY_ACTIVE';

  /// Selección múltiple desde la galería. Lista vacía si se cancela.
  Future<List<CapturedFrame>> importFromGallery({int? limit}) async {
    final gallery = _gallery;
    if (gallery == null) return [await _placeholder()];
    final paths = await _guardPlugin(() => gallery.pickImages(limit: limit));
    return [for (final p in paths) CapturedFrame.file(p)];
  }

  /// Abre el recortador manual. `null` si se cancela o no está disponible.
  Future<String?> cropManually(String sourcePath) async {
    final cropper = _cropper;
    if (cropper == null) {
      throw const ScannerException('El recorte manual solo está disponible en Android e iOS.');
    }
    return _guardPlugin(() => cropper.crop(sourcePath));
  }

  /// Libera los temporales del escáner nativo (tras copiarlos a la app).
  Future<void> cleanTemporaryFiles() async {
    if (_native is! CunningNativeScanner) return;
    try {
      await CunningDocumentScanner.cleanCache();
    } catch (e) {
      debugPrint('[scanner] cleanCache: $e');
    }
  }

  Future<CapturedFrame> _placeholder({bool isIdCard = false}) async {
    final seed = _seed();
    final bytes = await compute(_renderPlaceholder, (seed, isIdCard));
    return CapturedFrame.memory(bytes);
  }

  static Uint8List _renderPlaceholder((int, bool) args) =>
      PlaceholderPageRenderer.render(seed: args.$1, isIdCard: args.$2);

  /// Traduce los errores de los plugins a excepciones de la app.
  Future<T> _guardPlugin<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on CunningDocumentScannerException catch (e) {
      if (e.code == 'permission_denied') {
        throw PermissionDeniedException('Permiso de cámara denegado', e);
      }
      _logFailure('${e.code ?? 'error'}: ${e.message}', e);
      throw ScannerException('El escáner no pudo completar la captura (${e.code ?? 'error'}: ${e.message})', e);
    } on PlatformException catch (e) {
      if (e.code.contains('denied') || e.code.contains('access')) {
        throw PermissionDeniedException('Permiso denegado (${e.code})', e);
      }
      _logFailure('${e.code}: ${e.message}', e);
      throw ScannerException('Error del sistema al capturar (${e.code}${e.message == null ? '' : ': ${e.message}'})', e);
    } on MissingPluginException catch (e) {
      _logFailure('MissingPlugin: ${e.message}', e);
      throw ScannerException('Escáner no disponible en este dispositivo (${e.message})', e);
    }
  }

  /// `debugPrint` también llega a logcat en release (`flutter logs`).
  void _logFailure(String detail, Object error) {
    lastScannerError = detail;
    debugPrint('[scanner] $detail ($error)');
  }
}
