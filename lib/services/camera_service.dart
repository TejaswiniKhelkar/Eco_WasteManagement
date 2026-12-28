import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../models/report_waste_models.dart';

/// Outcome status of a camera or gallery image pick attempt.
enum PhotoPickStatus {
  success,
  cancelled,
  permissionDenied,
  error,
}

/// Result returned by [CameraService.pickPhoto].
class PhotoPickResult {
  const PhotoPickResult._({
    required this.status,
    this.bytes,
    this.fileName,
    this.tempPath,
    this.message,
  });

  const PhotoPickResult.success({
    required Uint8List bytes,
    required String fileName,
    String? tempPath,
  }) : this._(
          status: PhotoPickStatus.success,
          bytes: bytes,
          fileName: fileName,
          tempPath: tempPath,
        );

  const PhotoPickResult.cancelled()
      : this._(status: PhotoPickStatus.cancelled);

  const PhotoPickResult.failure({
    required PhotoPickStatus status,
    required String message,
  }) : this._(
          status: status,
          message: message,
        );

  final PhotoPickStatus status;
  final Uint8List? bytes;
  final String? fileName;
  final String? tempPath;
  final String? message;

  bool get isSuccess => status == PhotoPickStatus.success && bytes != null;
}

/// Abstraction over device camera and gallery picking for testing & decoupling.
abstract interface class CameraService {
  Future<PhotoPickResult> pickPhoto(PhotoSource source);

  Future<bool> openAppSettings();
}

/// `image_picker`-backed implementation of [CameraService].
class ImagePickerCameraService implements CameraService {
  const ImagePickerCameraService({
    this.picker,
  });

  final ImagePicker? picker;

  @override
  Future<PhotoPickResult> pickPhoto(PhotoSource source) async {
    try {
      final imagePicker = picker ?? ImagePicker();
      final imageSource = source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery;

      final picked = await imagePicker.pickImage(
        source: imageSource,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 88,
        requestFullMetadata: false,
      );

      if (picked == null) {
        return const PhotoPickResult.cancelled();
      }

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        return const PhotoPickResult.failure(
          status: PhotoPickStatus.error,
          message: 'Selected image appears empty. Please choose another photo.',
        );
      }

      final resolvedName = picked.name.trim().isNotEmpty
          ? picked.name
          : (source == PhotoSource.camera
              ? 'ecocycle_capture.jpg'
              : 'ecocycle_gallery.jpg');

      return PhotoPickResult.success(
        bytes: bytes,
        fileName: resolvedName,
        tempPath: picked.path,
      );
    } on PlatformException catch (error) {
      final code = error.code.toLowerCase();
      if (code.contains('denied') || code.contains('permission')) {
        final target = source == PhotoSource.camera ? 'Camera' : 'Photo library';
        return PhotoPickResult.failure(
          status: PhotoPickStatus.permissionDenied,
          message:
              '$target permission was denied. Enable access in app settings to attach a photo.',
        );
      }
      return PhotoPickResult.failure(
        status: PhotoPickStatus.error,
        message: error.message ?? 'Unable to access ${source.name}.',
      );
    } catch (_) {
      return const PhotoPickResult.failure(
        status: PhotoPickStatus.error,
        message: 'Could not capture or load the selected image. Please try again.',
      );
    }
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}
