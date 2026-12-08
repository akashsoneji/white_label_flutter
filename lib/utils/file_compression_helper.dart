import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Compresses large image files before upload (shared by API uploads and KYC UI).
class FileCompressionHelper {
  static const int maxFileSize = 1500 * 1024; // 1.5 MB

  static Future<File> compressIfNeeded(File file) async {
    final int fileSize = await file.length();
    if (fileSize <= maxFileSize) return file;

    final tempDir = await getTemporaryDirectory();
    final targetPath = p.join(
      tempDir.path,
      'compressed_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );

    final result = await FlutterImageCompress.compressAndGetFile(
      file.path,
      targetPath,
      quality: 85,
      minWidth: 1080,
      minHeight: 1080,
    );

    if (result == null) return file;
    return File(result.path);
  }

  /// Re-encodes an image as JPEG with falling quality/size until it is at
  /// most [maxBytes]. Returns the smallest result, which may still be larger.
  static Future<File> compressImageToLimit(File file, int maxBytes) async {
    if (await file.length() <= maxBytes) return file;

    final tempDir = await getTemporaryDirectory();
    var best = file;
    var bestSize = await file.length();
    const attempts = [(85, 2000), (75, 1600), (60, 1280), (45, 1080)];
    for (final (quality, side) in attempts) {
      final result = await FlutterImageCompress.compressAndGetFile(
        file.path,
        p.join(
          tempDir.path,
          'kyc_${DateTime.now().microsecondsSinceEpoch}.jpg',
        ),
        quality: quality,
        minWidth: side,
        minHeight: side,
      );
      if (result == null) continue;
      final size = await result.length();
      if (size < bestSize) {
        best = File(result.path);
        bestSize = size;
      }
      if (size <= maxBytes) break;
    }
    return best;
  }
}
