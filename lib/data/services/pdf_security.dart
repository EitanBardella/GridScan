import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pdf/pdf.dart' as pdf;
// `PdfEncryption.encrypt` recibe tipos de formato que `package:pdf` no
// exporta: no hay otra forma de implementar un cifrado propio.
// ignore_for_file: implementation_imports
import 'package:pdf/src/pdf/format/dict.dart' as pdf;
import 'package:pdf/src/pdf/format/num.dart' as pdf;
import 'package:pdf/src/pdf/format/object_base.dart' as pdf;
import 'package:pdf/src/pdf/format/string.dart' as pdf;
import 'package:pointycastle/export.dart' as pc;

/// Permisos de un PDF cifrado (bits de /P, ISO 32000-2 tabla 22).
class PdfPermissionSet {
  const PdfPermissionSet({this.print = true, this.copy = false, this.edit = false});

  final bool print;
  final bool copy;
  final bool edit;

  int get flags {
    // Bits 7-8 y 13-32 reservados a 1; el resto según los permisos.
    var p = 0xFFFFF0C0;
    if (print) p |= (1 << 2) | (1 << 11); // imprimir + alta calidad
    if (edit) p |= (1 << 3) | (1 << 5) | (1 << 8) | (1 << 10); // modificar, anotar, formularios, ensamblar
    if (copy) p |= (1 << 4) | (1 << 9); // copiar + accesibilidad
    return p.toSigned(32);
  }
}

/// Cifrado estándar de PDF con AES-256 (manejador /Standard V5 R6, el de
/// PDF 2.0) para documentos generados con `package:pdf`. Implementación
/// propia y abierta (sin librerías comerciales).
class PdfAes256Encryption extends pdf.PdfEncryption {
  PdfAes256Encryption(
    super.pdfDocument, {
    required String userPassword,
    String? ownerPassword,
    PdfPermissionSet permissions = const PdfPermissionSet(),
    math.Random? random,
  }) : _random = random ?? math.Random.secure() {
    final rnd = _random;
    _fileKey = _bytes(rnd, 32);
    final user = _password(userPassword);
    final owner = _password((ownerPassword == null || ownerPassword.isEmpty) ? userPassword : ownerPassword);

    final uValidation = _bytes(rnd, 8), uKey = _bytes(rnd, 8);
    final u = Uint8List.fromList([...hash(user, uValidation), ...uValidation, ...uKey]);
    final ue = _aesCbc(hash(user, uKey), Uint8List(16), _fileKey, encrypt: true);

    final oValidation = _bytes(rnd, 8), oKey = _bytes(rnd, 8);
    final o = Uint8List.fromList([...hash(owner, oValidation, u), ...oValidation, ...oKey]);
    final oe = _aesCbc(hash(owner, oKey, u), Uint8List(16), _fileKey, encrypt: true);

    final p = permissions.flags;
    final perms = Uint8List(16)
      ..setAll(0, [p & 0xFF, (p >> 8) & 0xFF, (p >> 16) & 0xFF, (p >> 24) & 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
      ..setAll(8, 'Tadb'.codeUnits)
      ..setAll(12, _bytes(rnd, 4));
    final permsEnc = _aesEcb(_fileKey, perms);

    pdf.PdfString bin(Uint8List v) => pdf.PdfString(v, format: pdf.PdfStringFormat.binary, encrypted: false);
    params
      ..['/Filter'] = const pdf.PdfName('/Standard')
      ..['/V'] = const pdf.PdfNum(5)
      ..['/R'] = const pdf.PdfNum(6)
      ..['/Length'] = const pdf.PdfNum(256)
      ..['/CF'] = pdf.PdfDict({
        '/StdCF': pdf.PdfDict({
          '/AuthEvent': const pdf.PdfName('/DocOpen'),
          '/CFM': const pdf.PdfName('/AESV3'),
          '/Length': const pdf.PdfNum(32),
        }),
      })
      ..['/StmF'] = const pdf.PdfName('/StdCF')
      ..['/StrF'] = const pdf.PdfName('/StdCF')
      ..['/O'] = bin(o)
      ..['/U'] = bin(u)
      ..['/OE'] = bin(oe)
      ..['/UE'] = bin(ue)
      ..['/Perms'] = bin(permsEnc)
      ..['/P'] = pdf.PdfNum(p);
  }

  final math.Random _random;
  late final Uint8List _fileKey;

  /// Cada cadena o flujo: IV aleatorio + AES-256-CBC con relleno PKCS#7.
  @override
  Uint8List encrypt(Uint8List input, pdf.PdfObjectBase object) {
    final iv = _bytes(_random, 16);
    final pad = 16 - input.length % 16;
    final padded = Uint8List(input.length + pad)
      ..setAll(0, input)
      ..fillRange(input.length, input.length + pad, pad);
    return Uint8List.fromList([...iv, ..._aesCbc(_fileKey, iv, padded, encrypt: true)]);
  }

  /// Contraseña en UTF-8, como mucho 127 bytes (ISO 32000-2 §7.6.4.3.3).
  static Uint8List _password(String password) {
    final bytes = utf8.encode(password);
    return Uint8List.fromList(bytes.length > 127 ? bytes.sublist(0, 127) : bytes);
  }

  /// Algoritmo 2.B (hash iterativo SHA-256/384/512 de la revisión 6).
  static Uint8List hash(Uint8List password, Uint8List salt, [Uint8List? userKey]) {
    final udata = userKey ?? Uint8List(0);
    var k = Uint8List.fromList(crypto.sha256.convert([...password, ...salt, ...udata]).bytes);
    var e = Uint8List(0);
    for (var round = 0; round < 64 || e.last > round - 32; round++) {
      final block = [...password, ...k, ...udata];
      final k1 = Uint8List(block.length * 64);
      for (var i = 0; i < 64; i++) {
        k1.setAll(i * block.length, block);
      }
      e = _aesCbc(k.sublist(0, 16), k.sublist(16, 32), k1, encrypt: true);
      final mod = e.sublist(0, 16).fold<int>(0, (a, b) => a + b) % 3;
      final digest = switch (mod) { 0 => crypto.sha256, 1 => crypto.sha384, _ => crypto.sha512 };
      k = Uint8List.fromList(digest.convert(e).bytes);
    }
    return k.sublist(0, 32);
  }

  /// AES-CBC sin relleno (la entrada ya es múltiplo de 16).
  static Uint8List _aesCbc(Uint8List key, Uint8List iv, Uint8List data, {required bool encrypt}) {
    final cipher = pc.CBCBlockCipher(pc.AESEngine())..init(encrypt, pc.ParametersWithIV(pc.KeyParameter(key), iv));
    final out = Uint8List(data.length);
    for (var offset = 0; offset < data.length; offset += 16) {
      cipher.processBlock(data, offset, out, offset);
    }
    return out;
  }

  static Uint8List _aesEcb(Uint8List key, Uint8List block) {
    final cipher = pc.AESEngine()..init(true, pc.KeyParameter(key));
    final out = Uint8List(16);
    cipher.processBlock(block, 0, out, 0);
    return out;
  }

  static Uint8List _bytes(math.Random rnd, int n) => Uint8List.fromList([for (var i = 0; i < n; i++) rnd.nextInt(256)]);
}
