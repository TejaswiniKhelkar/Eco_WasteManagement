import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../models/report_waste_models.dart';

/// Outcome status of a camera or gallery image pick attempt.
enum PhotoPickStatus {
  success,
  cancelled,
  permissionDenied,
  permissionDeniedForever,
  cameraUnavailable,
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

  bool get isPermissionIssue =>
      status == PhotoPickStatus.permissionDenied ||
      status == PhotoPickStatus.permissionDeniedForever;
}

/// Abstraction over device camera and gallery picking for testing & decoupling.
abstract interface class CameraService {
  Future<PhotoPickResult> pickPhoto(PhotoSource source);

  Future<bool> openAppSettings();
}

/// `image_picker`-backed implementation of [CameraService] with explicit
/// handling for permissions, missing cameras, unsupported platforms, and
/// Android activity restoration.
class ImagePickerCameraService implements CameraService {
  const ImagePickerCameraService({
    this.picker,
  });

  final ImagePicker? picker;

  @override
  Future<PhotoPickResult> pickPhoto(PhotoSource source) async {
    final imagePicker = picker ?? ImagePicker();

    try {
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

      return _buildSuccessFromXFile(picked, source);
    } on PlatformException catch (error) {
      return _mapPlatformException(error, source);
    } on UnimplementedError {
      if (source == PhotoSource.camera) {
        return const PhotoPickResult.failure(
          status: PhotoPickStatus.cameraUnavailable,
          message:
              'Direct camera capture is unavailable on this platform. Upload an image from gallery instead.',
        );
      }
      return const PhotoPickResult.failure(
        status: PhotoPickStatus.error,
        message: 'Image selection is unavailable on this platform.',
      );
    } on UnsupportedError {
      if (source == PhotoSource.camera) {
        return const PhotoPickResult.failure(
          status: PhotoPickStatus.cameraUnavailable,
          message:
              'Direct camera capture is unsupported here. Upload an image from gallery instead.',
        );
      }
      return const PhotoPickResult.failure(
        status: PhotoPickStatus.error,
        message: 'Image selection is not supported on this device.',
      );
    } on MissingPluginException {
      return PhotoPickResult.failure(
        status: source == PhotoSource.camera
            ? PhotoPickStatus.cameraUnavailable
            : PhotoPickStatus.error,
        message: source == PhotoSource.camera
            ? 'Camera plugin is unavailable on this platform. Use Upload Gallery instead.'
            : 'Gallery picker plugin is unavailable on this platform.',
      );
    } catch (_) {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final recovered = await _tryRetrieveLostAndroidImage(imagePicker, source);
        if (recovered != null) return recovered;
      }
      return const PhotoPickResult.failure(
        status: PhotoPickStatus.error,
        message:
            'Could not capture or load the selected image. Please try again or use gallery upload.',
      );
    }
  }

  Future<PhotoPickResult> _buildSuccessFromXFile(
    XFile picked,
    PhotoSource source,
  ) async {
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
      tempPath: picked.path.isEmpty ? null : picked.path,
    );
  }

  PhotoPickResult _mapPlatformException(
    PlatformException error,
    PhotoSource source,
  ) {
    final code = error.code.toLowerCase();
    final rawMessage = (error.message ?? '').toLowerCase();

    if (code.contains('denied') ||
        code.contains('permission') ||
        rawMessage.contains('permission')) {
      final target = source == PhotoSource.camera ? 'Camera' : 'Photo library';
      final isPermanent =
          code.contains('forever') ||
          code.contains('permanent') ||
          rawMessage.contains('permanently') ||
          rawMessage.contains('never ask again');

      if (isPermanent) {
        return PhotoPickResult.failure(
          status: PhotoPickStatus.permissionDeniedForever,
          message:
              '$target permission is permanently denied. Open app settings or use Upload Gallery.',
        );
      }

      return PhotoPickResult.failure(
        status: PhotoPickStatus.permissionDenied,
        message:
            '$target permission was denied. Enable access in app settings to attach a photo.',
      );
    }

    if (code.contains('no_available_camera') ||
        code.contains('camera_unavailable') ||
        code.contains('camera_not_available') ||
        rawMessage.contains('no camera') ||
        rawMessage.contains('camera unavailable')) {
      return const PhotoPickResult.failure(
        status: PhotoPickStatus.cameraUnavailable,
        message:
            'No camera hardware is available on this device. Upload an image from gallery instead.',
      );
    }

    if (code.contains('already_active')) {
      return const PhotoPickResult.failure(
        status: PhotoPickStatus.error,
        message:
            'Camera or image picker is already active. Complete or cancel it first.',
      );
    }

    return PhotoPickResult.failure(
      status: PhotoPickStatus.error,
      message: error.message ?? 'Unable to access ${source.name}.',
    );
  }

  Future<PhotoPickResult?> _tryRetrieveLostAndroidImage(
    ImagePicker imagePicker,
    PhotoSource source,
  ) async {
    try {
      final lost = await imagePicker.retrieveLostData();
      if (!lost.isEmpty && lost.file != null) {
        return _buildSuccessFromXFile(lost.file!, source);
      }
    } catch (_) {
      // Ignore secondary recovery errors.
    }
    return null;
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}
