import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';

/// File format and naming for sealed (encrypted) assets.
///
/// Pure Dart on purpose: `scripts/build_sealed.dart` writes the files with
/// this code at build time and the app reads them with the same code.
///
/// A sealed file is `[flags: 1 byte][iv: 16 bytes][AES-256-CTR ciphertext]`.
/// The plaintext is gzipped first when that makes it smaller, because
/// encrypted bytes no longer compress inside the APK.

/// Folder (asset key prefix) that holds every sealed file.
const String sealedAssetFolder = 'assets/sealed/';

const int _flagGzip = 1;
const int _ivLength = 16;
const int _headerLength = 1 + _ivLength;

// Mixed into the key so the build secret alone does not open the files.
const List<int> _keySalt = <int>[
  0x7a,
  0x1d,
  0xc4,
  0x52,
  0x9e,
  0x03,
  0xb8,
  0x6f,
  0x21,
  0xe7,
  0x4b,
  0xd0,
  0x95,
  0x3c,
  0xaa,
  0x18,
];

/// Turns the per-build secret into the 32-byte key.
Uint8List sealKeyFromSecret(String secret) {
  final digest = sha256.convert(<int>[...utf8.encode(secret), ..._keySalt]);
  return Uint8List.fromList(digest.bytes);
}

/// The asset key exactly as the app's asset channel reports it.
///
/// Flutter percent-encodes a key before sending it to the engine, so the
/// build script and the app must both hash this form.
String normalizeAssetKey(String assetKey) =>
    Uri.decodeFull(Uri(path: Uri.encodeFull(assetKey)).path);

/// File name of [assetKey] inside [sealedAssetFolder].
///
/// A keyed hash, so the name reveals neither the original path nor the type.
String sealedAssetName(Uint8List key, String assetKey) {
  final mac = Hmac(sha256, key).convert(utf8.encode(assetKey));
  return mac.toString().substring(0, 32);
}

/// Encrypts [plain]. [iv] must be 16 random bytes, new for every file.
Uint8List sealAsset(Uint8List key, Uint8List plain, Uint8List iv) {
  assert(iv.length == _ivLength);
  final zipped = gzip.encode(plain);
  final useGzip = zipped.length < plain.length;
  final cipher = _cipher(
    key,
  ).encryptBytes(useGzip ? zipped : plain, iv: IV(iv));
  return (BytesBuilder(copy: false)
        ..addByte(useGzip ? _flagGzip : 0)
        ..add(iv)
        ..add(cipher.bytes))
      .takeBytes();
}

/// Reverses [sealAsset].
Uint8List openSealedAsset(Uint8List key, Uint8List sealed) {
  if (sealed.length < _headerLength) {
    throw const FormatException('Sealed asset is too short');
  }
  final flags = sealed[0];
  final iv = Uint8List.sublistView(sealed, 1, _headerLength);
  final body = Uint8List.sublistView(sealed, _headerLength);
  final plain = _cipher(key).decryptBytes(Encrypted(body), iv: IV(iv));
  final bytes = flags & _flagGzip != 0 ? gzip.decode(plain) : plain;
  return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
}

Encrypter _cipher(Uint8List key) =>
    Encrypter(AES(Key(key), mode: AESMode.ctr, padding: null));
