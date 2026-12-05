import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Resultado de pedir autenticación para una carpeta protegida.
enum AuthOutcome {
  granted,
  denied,

  /// El dispositivo no tiene huella, rostro ni bloqueo de pantalla.
  unavailable,
}

/// Puerto hacia la biometría del sistema (inyectable en tests).
abstract interface class DeviceAuthenticator {
  Future<bool> isSupported();
  Future<bool> authenticate(String reason);
}

/// `local_auth`: huella / rostro con respaldo de PIN, patrón o contraseña.
class LocalAuthAuthenticator implements DeviceAuthenticator {
  LocalAuthAuthenticator([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } on PlatformException catch (e) {
      debugPrint('[auth] $e');
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) =>
      _auth.authenticate(localizedReason: reason, biometricOnly: false, persistAcrossBackgrounding: true);
}

/// Pide la huella o la credencial del dispositivo para abrir, proteger o
/// desproteger carpetas.
class FolderLockService {
  FolderLockService(this._authenticator);

  final DeviceAuthenticator _authenticator;

  Future<AuthOutcome> authenticate(String reason) async {
    if (!await _authenticator.isSupported()) return AuthOutcome.unavailable;
    try {
      return await _authenticator.authenticate(reason) ? AuthOutcome.granted : AuthOutcome.denied;
    } on LocalAuthException catch (e) {
      debugPrint('[auth] $e');
      return switch (e.code) {
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.noBiometricsEnrolled =>
          AuthOutcome.unavailable,
        _ => AuthOutcome.denied,
      };
    } on PlatformException catch (e) {
      debugPrint('[auth] $e');
      return AuthOutcome.denied;
    }
  }
}
