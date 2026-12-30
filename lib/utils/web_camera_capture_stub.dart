import 'package:flutter/material.dart';

import '../services/camera_service.dart';

/// Non-web stub returning [PhotoPickStatus.cameraUnavailable] if invoked on
/// non-browser targets.
Future<PhotoPickResult> openWebCameraCaptureDialog(BuildContext context) async {
  return const PhotoPickResult.failure(
    status: PhotoPickStatus.cameraUnavailable,
    message:
        'Browser live camera is only available on Flutter Web. Use Upload Gallery instead.',
  );
}
