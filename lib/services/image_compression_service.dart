import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';

import '../utils/temp_file_helper.dart';

/// Result returned by [ImageCompressionService.compressImage].
class ImageCompressionResult {
  const ImageCompressionResult({
    required this.bytes,
    required this.fileName,
    required this.originalSizeBytes,
    required this.compressedSizeBytes,
    required this.wasCompressed,
    this.note,
  });

  final Uint8List bytes;
  final String fileName;
  final int originalSizeBytes;
  final int compressedSizeBytes;
  final bool wasCompressed;
  final String? note;
}

/// Service interface for resizing and compressing waste report images.
abstract interface class ImageCompressionService {
  Future<ImageCompressionResult> compressImage({
    required Uint8List sourceBytes,
    required String fileName,
    String? tempPath,
  });

  Future<void> cleanupTemporaryFile(String? path);
}

/// `flutter_image_compress`-backed implementation targeting <= 1280px JPEG.
class FlutterImageCompressionService implements ImageCompressionService {
  const FlutterImageCompressionService({
    this.maxDimension = 1280,
    this.quality = 75,
  });

  final int maxDimension;
  final int quality;

  @override
  Future<ImageCompressionResult> compressImage({
    required Uint8List sourceBytes,
    required String fileName,
    String? tempPath,
  }) async {
    final originalSize = sourceBytes.length;

    try {
      final compressed = await FlutterImageCompress.compressWithList(
        sourceBytes,
        minWidth: maxDimension,
        minHeight: maxDimension,
        quality: quality,
        format: CompressFormat.jpeg,
      );

      // Remove the transient picker file now that bytes are safely processed.
      await cleanupTemporaryFile(tempPath);

      if (compressed.isNotEmpty && compressed.length <= originalSize) {
        return ImageCompressionResult(
          bytes: compressed,
          fileName: _normalizeJpegFileName(fileName),
          originalSizeBytes: originalSize,
          compressedSizeBytes: compressed.length,
          wasCompressed: true,
          note: 'Resized & compressed',
        );
      }

      return ImageCompressionResult(
        bytes: sourceBytes,
        fileName: fileName,
        originalSizeBytes: originalSize,
        compressedSizeBytes: originalSize,
        wasCompressed: false,
        note: 'Optimized original size retained',
      );
    } catch (_) {
      await cleanupTemporaryFile(tempPath);
      return ImageCompressionResult(
        bytes: sourceBytes,
        fileName: fileName,
        originalSizeBytes: originalSize,
        compressedSizeBytes: originalSize,
        wasCompressed: false,
        note: 'Compression unavailable; original image kept',
      );
    }
  }

  @override
  Future<void> cleanupTemporaryFile(String? path) =>
      deleteTempFileIfExists(path);

  static String _normalizeJpegFileName(String rawName) {
    final trimmed = rawName.trim();
    if (trimmed.isEmpty) return 'ecocycle_photo.jpg';
    final dotIndex = trimmed.lastIndexOf('.');
    if (dotIndex <= 0) return '$trimmed.jpg';
    return '${trimmed.substring(0, dotIndex)}.jpg';
  }
}
