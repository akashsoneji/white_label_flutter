import 'dart:convert';
import 'dart:typed_data';

import 'package:crm_app/core/sealed_assets/sealed_asset_codec.dart';
import 'package:crm_app/core/sealed_assets/sealed_assets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the engine: answers `flutter/assets` from [files].
class _FakeEngine implements BinaryMessenger {
  _FakeEngine(this.files);

  final Map<String, Uint8List> files;
  final List<String> requested = <String>[];

  @override
  Future<ByteData?>? send(String channel, ByteData? message) async {
    if (channel != 'flutter/assets') return ByteData(1);
    final key = utf8.decode(Uint8List.sublistView(message!));
    requested.add(key);
    final file = files[key];
    return file == null ? null : ByteData.sublistView(file);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {}

  @override
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
  ) async {}
}

Uint8List _iv(int seed) => Uint8List.fromList(List<int>.filled(16, seed));

Future<String?> _load(BinaryMessenger messenger, String assetKey) async {
  final encoded = utf8.encode(Uri(path: Uri.encodeFull(assetKey)).path);
  final reply = await messenger.send(
    'flutter/assets',
    ByteData.sublistView(encoded),
  );
  return reply == null ? null : utf8.decode(Uint8List.sublistView(reply));
}

void main() {
  final key = sealKeyFromSecret('test-secret');

  group('sealed asset codec', () {
    test('round-trips text and binary data', () {
      final text = Uint8List.fromList(utf8.encode('{"en": "Hello"}' * 50));
      final binary = Uint8List.fromList(List<int>.generate(5000, (i) => i * 7));
      for (final plain in <Uint8List>[text, binary, Uint8List(0)]) {
        final sealed = sealAsset(key, plain, _iv(3));
        expect(openSealedAsset(key, sealed), plain);
      }
    });

    test('sealed bytes do not contain the original text', () {
      final plain = Uint8List.fromList(utf8.encode('api.giivaacapital.com'));
      final sealed = sealAsset(key, plain, _iv(9));
      expect(latin1.decode(sealed), isNot(contains('giivaa')));
    });

    test('names hide the path and differ per key', () {
      final name = sealedAssetName(key, 'assets/translations/en.json');
      expect(name, hasLength(32));
      expect(name, isNot(contains('translations')));
      expect(
        sealedAssetName(
          sealKeyFromSecret('other'),
          'assets/translations/en.json',
        ),
        isNot(name),
      );
    });

    test('the wrong key cannot open a file', () {
      final plain = Uint8List.fromList(utf8.encode('secret config ' * 20));
      final sealed = sealAsset(key, plain, _iv(1));
      Object? opened;
      try {
        opened = openSealedAsset(sealKeyFromSecret('wrong'), sealed);
      } catch (_) {
        opened = null;
      }
      expect(opened, isNot(plain));
    });
  });

  group('SealedAssetMessenger', () {
    const assetKey = 'assets/translations/en.json';
    late _FakeEngine engine;
    late SealedAssetMessenger messenger;

    setUp(() {
      final plain = Uint8List.fromList(utf8.encode('{"hello":"world"}'));
      engine = _FakeEngine(<String, Uint8List>{
        '$sealedAssetFolder${sealedAssetName(key, assetKey)}': sealAsset(
          key,
          plain,
          _iv(5),
        ),
        'assets/font/plain.txt': Uint8List.fromList(utf8.encode('plain')),
        'packages/other/data.txt': Uint8List.fromList(utf8.encode('pkg')),
      });
      messenger = SealedAssetMessenger(engine, key);
    });

    test('decrypts a sealed asset requested by its original key', () async {
      expect(await _load(messenger, assetKey), '{"hello":"world"}');
      expect(engine.requested.single, startsWith(sealedAssetFolder));
    });

    test(
      'falls back to the original file when no sealed copy exists',
      () async {
        expect(await _load(messenger, 'assets/font/plain.txt'), 'plain');
      },
    );

    test('leaves other packages and missing assets alone', () async {
      expect(await _load(messenger, 'packages/other/data.txt'), 'pkg');
      expect(await _load(messenger, 'assets/missing.png'), isNull);
    });
  });
}
