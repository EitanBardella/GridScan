import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../../core/errors/exceptions.dart';
import '../../domain/domain.dart';

/// Reconocedor de texto sobre una imagen en disco (inyectable en tests).
abstract interface class TextRecognizerPort {
  Future<String> recognize(String imagePath);
  Future<void> close();
}

/// ML Kit Text Recognition v2 (alfabeto latino: español, inglés, francés,
/// portugués, alemán, italiano…). Corre 100 % en el dispositivo.
class MlKitTextRecognizer implements TextRecognizerPort {
  MlKitTextRecognizer() : _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  @override
  Future<String> recognize(String imagePath) async {
    final result = await _recognizer.processImage(InputImage.fromFilePath(imagePath));
    return result.text;
  }

  @override
  Future<void> close() => _recognizer.close();
}

/// Motor OCR offline. Sin reconocedor nativo (tests, escritorio) informa
/// de forma segura con una [OcrException] en lugar de fallar.
class OcrEngineService {
  OcrEngineService({TextRecognizerPort? recognizer}) : _recognizer = recognizer;

  factory OcrEngineService.platformDefault() {
    final mobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
    return OcrEngineService(recognizer: mobile ? MlKitTextRecognizer() : null);
  }

  final TextRecognizerPort? _recognizer;

  bool get isAvailable => _recognizer != null;

  /// Reconoce el texto de la imagen mostrada de [page] y lo devuelve en la
  /// página (`ocrText`, cadena vacía si no hay texto).
  Future<ScannedPage> recognizePage(ScannedPage page) async {
    final recognizer = _recognizer;
    if (recognizer == null) {
      throw const OcrException('El reconocimiento de texto solo está disponible en Android e iOS.');
    }
    final path = page.displayImagePath;
    if (!await File(path).exists()) {
      throw const FileStorageException('No se encontró la imagen de la página');
    }
    try {
      final raw = await recognizer.recognize(path);
      return page.copyWith(ocrText: normalize(raw));
    } on MissingPluginException catch (e) {
      throw OcrException('El motor OCR no está disponible en este dispositivo.', e);
    } on PlatformException catch (e) {
      throw OcrException('No se pudo reconocer el texto (${e.code})', e);
    }
  }

  /// Reconoce el texto de una imagen cualquiera (p. ej. una página de un
  /// PDF escaneado renderizada para el Modo Lectura).
  Future<String> recognizeImageFile(String imagePath) async {
    final recognizer = _recognizer;
    if (recognizer == null) {
      throw const OcrException('El reconocimiento de texto solo está disponible en Android e iOS.');
    }
    try {
      return normalize(await recognizer.recognize(imagePath));
    } on MissingPluginException catch (e) {
      throw OcrException('El motor OCR no está disponible en este dispositivo.', e);
    } on PlatformException catch (e) {
      throw OcrException('No se pudo reconocer el texto (${e.code})', e);
    }
  }

  Future<void> dispose() async => _recognizer?.close();

  /// Limpia espacios sobrantes y colapsa más de una línea en blanco.
  static String normalize(String text) => text
      .replaceAll('\r\n', '\n')
      .split('\n')
      .map((l) => l.trimRight())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  /// Texto de varias páginas, separadas por un encabezado.
  static String joinPages(List<ScannedPage> pages) {
    final withText = [for (final (i, p) in pages.indexed) if (p.hasOcr) (i + 1, p.ocrText!.trim())];
    if (withText.length == 1 && pages.length == 1) return withText.single.$2;
    return withText.map((e) => '— Página ${e.$1} —\n${e.$2}').join('\n\n');
  }
}
