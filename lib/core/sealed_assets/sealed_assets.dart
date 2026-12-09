import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'sealed_asset_codec.dart';

/// Runtime side of sealed (encrypted) assets.
///
/// A build made with `scripts/build_sealed.dart` ships every asset as an
/// encrypted file with a hashed name and passes the secret as
/// `--dart-define=ASSET_SEAL_KEY`. Without that define (debug runs, tests,
/// normal builds) nothing here changes how assets load.
abstract final class SealedAssets {
  static const String _secret = String.fromEnvironment('ASSET_SEAL_KEY');

  /// Whether this build ships sealed assets.
  static const bool enabled = _secret != '';

  static bool _bindingCreated = false;

  /// Use instead of `WidgetsFlutterBinding.ensureInitialized()`.
  static WidgetsBinding ensureInitialized() {
    if (enabled && !_bindingCreated) {
      _bindingCreated = true;
      _SealedAssetsBinding(sealKeyFromSecret(_secret));
    }
    return WidgetsFlutterBinding.ensureInitialized();
  }

  /// Makes widgets under [child] read assets through Dart.
  ///
  /// `Image.asset` otherwise asks the engine for the file directly, which
  /// skips the decryption in [SealedAssetMessenger].
  static Widget wrap(Widget child) {
    if (!enabled) return child;
    return DefaultAssetBundle(bundle: _bundle, child: child);
  }

  static final AssetBundle _bundle = _RootBundleProxy();
}

class _SealedAssetsBinding extends WidgetsFlutterBinding {
  _SealedAssetsBinding(this._key);

  final Uint8List _key;

  @override
  BinaryMessenger createBinaryMessenger() =>
      SealedAssetMessenger(super.createBinaryMessenger(), _key);
}

/// Answers asset requests from the sealed files, decrypting them on the way.
///
/// Every other channel, and any asset that has no sealed file (fonts and
/// third-party package assets), goes to [_inner] untouched.
class SealedAssetMessenger implements BinaryMessenger {
  SealedAssetMessenger(this._inner, this._key);

  final BinaryMessenger _inner;
  final Uint8List _key;

  static const String _channel = 'flutter/assets';

  /// Asset key prefixes the build script seals.
  static const List<String> sealedPrefixes = <String>[
    'assets/',
    'packages/tenax_chart/',
  ];

  // Larger files are decrypted off the UI thread.
  static const int _isolateThreshold = 96 * 1024;

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (channel != _channel || message == null) {
      return _inner.send(channel, message);
    }
    return _loadAsset(message);
  }

  Future<ByteData?> _loadAsset(ByteData message) async {
    final assetKey = Uri.decodeFull(
      utf8.decode(Uint8List.sublistView(message)),
    );
    final canBeSealed =
        !assetKey.startsWith(sealedAssetFolder) &&
        sealedPrefixes.any(assetKey.startsWith);
    if (!canBeSealed) return _inner.send(_channel, message);

    final sealedKey = '$sealedAssetFolder${sealedAssetName(_key, assetKey)}';
    final response = await _inner.send(
      _channel,
      ByteData.sublistView(utf8.encode(sealedKey)),
    );
    if (response == null) return _inner.send(_channel, message);

    final sealed = Uint8List.sublistView(response);
    final plain =
        sealed.length > _isolateThreshold
            ? await _openInIsolate(_key, sealed)
            : openSealedAsset(_key, sealed);
    return ByteData.sublistView(plain);
  }

  // Static so the closure sent to the isolate captures only these two lists.
  static Future<Uint8List> _openInIsolate(Uint8List key, Uint8List sealed) =>
      Isolate.run(() => openSealedAsset(key, sealed));

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      _inner.setMessageHandler(channel, handler);

  @override
  // The interface still declares it.
  // ignore: deprecated_member_use
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
  ) =>
  // ignore: deprecated_member_use
  _inner.handlePlatformMessage(channel, data, callback);
}

/// [rootBundle], except that [loadBuffer] reads through [load].
class _RootBundleProxy extends AssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);

  @override
  Future<String> loadString(String key, {bool cache = true}) =>
      rootBundle.loadString(key, cache: cache);

  @override
  Future<T> loadStructuredData<T>(
    String key,
    Future<T> Function(String value) parser,
  ) => rootBundle.loadStructuredData(key, parser);

  @override
  Future<T> loadStructuredBinaryData<T>(
    String key,
    FutureOr<T> Function(ByteData data) parser,
  ) => rootBundle.loadStructuredBinaryData(key, parser);

  @override
  void evict(String key) => rootBundle.evict(key);

  @override
  void clear() => rootBundle.clear();
}
