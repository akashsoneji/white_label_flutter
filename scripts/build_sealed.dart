// Builds the app with every asset encrypted.
//
//   dart run scripts/build_sealed.dart apk --release --flavor giivaa \
//     --dart-define=CLIENT=giivaa ... --obfuscate --split-debug-info=...
//
// All arguments go to `flutter build`. The script:
//   1. encrypts each asset listed in pubspec.yaml (and the tenax_chart
//      package's chart files) into assets/sealed/ under hashed names,
//   2. points both pubspecs at assets/sealed/ only,
//   3. runs `flutter build ... --dart-define=ASSET_SEAL_KEY=<new random key>`,
//   4. restores both pubspecs and deletes assets/sealed/, also on failure.
//
// Fonts listed under `fonts:` are still shipped as they are: the engine
// loads them itself, without going through Dart.
//
// If the script is killed mid-build, run it with `--restore` to put the
// pubspecs back.
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crm_app/core/sealed_assets/sealed_asset_codec.dart';
import 'package:yaml/yaml.dart';

const _appPubspec = 'pubspec.yaml';
const _chartPubspec = 'packages/tenax_chart/pubspec.yaml';
const _chartPackage = 'packages/tenax_chart';
const _backupSuffix = '.sealed-backup';

Future<void> main(List<String> args) async {
  if (args.contains('--restore')) {
    _restore();
    return;
  }
  if (args.isEmpty ||
      args.any((a) => a.startsWith('--dart-define=ASSET_SEAL_KEY'))) {
    stderr.writeln(
      'Usage: dart run scripts/build_sealed.dart <flutter build args>',
    );
    exit(64);
  }
  if (File('$_appPubspec$_backupSuffix').existsSync() ||
      File('$_chartPubspec$_backupSuffix').existsSync()) {
    stderr.writeln('A previous run did not finish. Run with --restore first.');
    exit(1);
  }

  final random = Random.secure();
  final secret = String.fromCharCodes(
    List<int>.generate(
      40,
      (_) => _alphabet.codeUnitAt(random.nextInt(_alphabet.length)),
    ),
  );
  final key = sealKeyFromSecret(secret);

  final assets = <String, File>{
    ..._listAssets(_appPubspec, prefix: ''),
    ..._listAssets(
      _chartPubspec,
      prefix: 'packages/tenax_chart/',
      root: _chartPackage,
    ),
  };

  final out = Directory(sealedAssetFolder);
  if (out.existsSync()) out.deleteSync(recursive: true);
  out.createSync(recursive: true);

  var exitCode = 1;
  try {
    var plainBytes = 0;
    var sealedBytes = 0;
    for (final entry in assets.entries) {
      final plain = entry.value.readAsBytesSync();
      final iv = Uint8List.fromList(
        List<int>.generate(16, (_) => random.nextInt(256)),
      );
      final sealed = sealAsset(key, plain, iv);
      File(
        '${out.path}${sealedAssetName(key, normalizeAssetKey(entry.key))}',
      ).writeAsBytesSync(sealed);
      plainBytes += plain.length;
      sealedBytes += sealed.length;
    }
    stdout.writeln(
      'Sealed ${assets.length} assets '
      '(${_kb(plainBytes)} → ${_kb(sealedBytes)}).',
    );

    File(_appPubspec).copySync('$_appPubspec$_backupSuffix');
    File(_chartPubspec).copySync('$_chartPubspec$_backupSuffix');
    _replaceAssetList(_appPubspec, <String>[sealedAssetFolder]);
    _replaceAssetList(_chartPubspec, const <String>[]);

    final process = await Process.start('flutter', <String>[
      'build',
      ...args,
      '--dart-define=ASSET_SEAL_KEY=$secret',
    ], mode: ProcessStartMode.inheritStdio);
    // Without these, Ctrl+C or a cancel kills this script before `finally`
    // can put the pubspecs back.
    final signals = <StreamSubscription<ProcessSignal>>[
      for (final signal in <ProcessSignal>[
        ProcessSignal.sigint,
        ProcessSignal.sigterm,
      ])
        signal.watch().listen((_) => process.kill()),
    ];
    exitCode = await process.exitCode;
    for (final s in signals) {
      await s.cancel();
    }
  } finally {
    _restore();
    if (out.existsSync()) out.deleteSync(recursive: true);
  }
  exit(exitCode);
}

const _alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// Asset key → file for every asset a pubspec bundles, minus font files.
Map<String, File> _listAssets(
  String pubspec, {
  required String prefix,
  String root = '.',
}) {
  final flutter =
      (loadYaml(File(pubspec).readAsStringSync()) as YamlMap)['flutter']
          as YamlMap?;
  final fontFiles = <String>{
    for (final family in (flutter?['fonts'] as YamlList? ?? YamlList()))
      for (final font in (family as YamlMap)['fonts'] as YamlList)
        (font as YamlMap)['asset'] as String,
  };
  final result = <String, File>{};
  for (final entry in (flutter?['assets'] as YamlList? ?? YamlList())) {
    final path = entry is String ? entry : (entry as YamlMap)['path'] as String;
    if (path.endsWith('/')) {
      final dir = Directory('$root/$path');
      if (!dir.existsSync())
        throw StateError('Missing asset folder $path in $pubspec');
      // Flutter does not descend into sub-folders of a listed folder.
      for (final file in dir.listSync().whereType<File>()) {
        final name = file.uri.pathSegments.last;
        if (name.startsWith('.')) continue;
        result['$prefix$path$name'] = file;
      }
    } else {
      final file = File('$root/$path');
      if (!file.existsSync())
        throw StateError('Missing asset $path in $pubspec');
      result['$prefix$path'] = file;
    }
  }
  result.removeWhere(
    (assetKey, _) => fontFiles.contains(assetKey.substring(prefix.length)),
  );
  return result;
}

/// Replaces the `assets:` list under `flutter:` with [entries].
void _replaceAssetList(String pubspec, List<String> entries) {
  final lines = File(pubspec).readAsLinesSync();
  final flutterAt = lines.indexOf('flutter:');
  final assetsAt = lines.indexWhere(
    (l) => l.trimRight() == '  assets:',
    flutterAt,
  );
  if (flutterAt < 0 || assetsAt < 0)
    throw StateError('No flutter assets list in $pubspec');
  var end = assetsAt + 1;
  // The list ends at the next key of the `flutter:` section or at a new
  // top-level key; blank lines and comments inside it go too.
  while (end < lines.length) {
    final line = lines[end];
    final isListLine =
        line.trim().isEmpty ||
        line.trimLeft().startsWith('#') ||
        line.startsWith('    ');
    if (!isListLine) break;
    end++;
  }
  lines.replaceRange(assetsAt, end, <String>[
    if (entries.isNotEmpty) ...<String>[
      '  assets:',
      for (final e in entries) '    - $e',
    ],
    '',
  ]);
  File(pubspec).writeAsStringSync('${lines.join('\n')}\n');
}

void _restore() {
  for (final pubspec in <String>[_appPubspec, _chartPubspec]) {
    final backup = File('$pubspec$_backupSuffix');
    if (backup.existsSync()) {
      backup.copySync(pubspec);
      backup.deleteSync();
      stdout.writeln('Restored $pubspec');
    }
  }
}

String _kb(int bytes) => '${(bytes / 1024).round()} KB';
