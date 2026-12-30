import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

import '../services/camera_service.dart';
import '../theme/app_theme.dart';

@JS('document')
external JSObject get _jsDocument;

@JS('navigator')
external JSObject get _jsNavigator;

@JS('window')
external JSObject get _jsWindow;

/// Opens a browser-supported live camera capture dialog using
/// `navigator.mediaDevices.getUserMedia` with permission handling and a
/// gallery-upload fallback signal.
Future<PhotoPickResult> openWebCameraCaptureDialog(BuildContext context) async {
  final isSecureContext =
      (_jsWindow['isSecureContext'] as JSBoolean?)?.toDart ?? true;
  if (!isSecureContext) {
    return const PhotoPickResult.failure(
      status: PhotoPickStatus.cameraUnavailable,
      message:
          'Browser camera requires HTTPS or localhost. Use Upload Gallery to select an image instead.',
    );
  }

  final mediaDevices = _jsNavigator['mediaDevices'];
  if (mediaDevices == null || mediaDevices.isUndefinedOrNull) {
    return const PhotoPickResult.failure(
      status: PhotoPickStatus.cameraUnavailable,
      message:
          'Camera capture is not supported in this browser. Use Upload Gallery to attach a photo.',
    );
  }

  final mediaDevicesObj = mediaDevices as JSObject;
  JSObject? stream;

  try {
    stream = await _requestCameraStream(mediaDevicesObj);
  } catch (error) {
    return _mapWebCameraError(error);
  }

  if (stream == null) {
    return const PhotoPickResult.failure(
      status: PhotoPickStatus.cameraUnavailable,
      message: 'No usable camera stream was returned by the browser.',
    );
  }

  if (!context.mounted) {
    _stopStream(stream);
    return const PhotoPickResult.cancelled();
  }

  try {
    final result = await showDialog<PhotoPickResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _WebCameraDialog(stream: stream!),
    );
    return result ?? const PhotoPickResult.cancelled();
  } finally {
    _stopStream(stream);
  }
}

Future<JSObject?> _requestCameraStream(JSObject mediaDevices) async {
  final preferredConstraints = <String, Object>{
    'audio': false,
    'video': <String, Object>{
      'facingMode': <String, Object>{'ideal': 'environment'},
    },
  }.jsify();

  try {
    final promise = mediaDevices.callMethod<JSPromise<JSAny?>>(
      'getUserMedia'.toJS,
      preferredConstraints,
    );
    return (await promise.toDart) as JSObject?;
  } catch (firstError) {
    final name = _extractDomExceptionName(firstError);
    if (name == 'NotAllowedError' ||
        name == 'PermissionDeniedError' ||
        name == 'NotFoundError' ||
        name == 'DevicesNotFoundError') {
      rethrow;
    }
    // Retry with minimal constraints on desktop webcams rejecting facingMode.
    final fallbackConstraints = <String, Object>{
      'audio': false,
      'video': true,
    }.jsify();
    final promise = mediaDevices.callMethod<JSPromise<JSAny?>>(
      'getUserMedia'.toJS,
      fallbackConstraints,
    );
    return (await promise.toDart) as JSObject?;
  }
}

PhotoPickResult _mapWebCameraError(Object error) {
  final name = _extractDomExceptionName(error);
  if (name == 'NotAllowedError' || name == 'PermissionDeniedError') {
    return const PhotoPickResult.failure(
      status: PhotoPickStatus.permissionDenied,
      message:
          'Camera permission was denied in your browser. Allow camera access in browser site settings or use Upload Gallery.',
    );
  }
  if (name == 'NotFoundError' ||
      name == 'DevicesNotFoundError' ||
      name == 'OverconstrainedError') {
    return const PhotoPickResult.failure(
      status: PhotoPickStatus.cameraUnavailable,
      message:
          'No camera device was detected by the browser. Use Upload Gallery to choose a photo instead.',
    );
  }
  if (name == 'NotReadableError' || name == 'TrackStartError') {
    return const PhotoPickResult.failure(
      status: PhotoPickStatus.error,
      message:
          'Camera is in use by another app or tab. Close it and retry, or use Upload Gallery.',
    );
  }
  return const PhotoPickResult.failure(
    status: PhotoPickStatus.cameraUnavailable,
    message:
        'Could not open browser camera. Use Upload Gallery to attach a waste photo.',
  );
}

String _extractDomExceptionName(Object error) {
  try {
    final jsObj = error as JSObject;
    final rawName = jsObj['name'];
    if (rawName != null && rawName.isA<JSString>()) {
      return (rawName as JSString).toDart;
    }
  } catch (_) {}
  final text = error.toString();
  for (final candidate in const [
    'NotAllowedError',
    'PermissionDeniedError',
    'NotFoundError',
    'DevicesNotFoundError',
    'OverconstrainedError',
    'NotReadableError',
    'TrackStartError',
  ]) {
    if (text.contains(candidate)) return candidate;
  }
  return '';
}

void _stopStream(JSObject stream) {
  try {
    final tracksAny = stream.callMethod<JSAny?>('getTracks'.toJS);
    if (tracksAny != null && tracksAny.isA<JSArray<JSAny?>>()) {
      final tracks = (tracksAny as JSArray<JSAny?>).toDart;
      for (final track in tracks) {
        if (track != null && track.isA<JSObject>()) {
          (track as JSObject).callMethod<JSAny?>('stop'.toJS);
        }
      }
    }
  } catch (_) {
    // Ignore track cleanup failures.
  }
}

class _WebCameraDialog extends StatefulWidget {
  const _WebCameraDialog({required this.stream});

  final JSObject stream;

  @override
  State<_WebCameraDialog> createState() => _WebCameraDialogState();
}

class _WebCameraDialogState extends State<_WebCameraDialog> {
  static int _viewCounter = 0;

  late final String _viewType;
  late final JSObject _videoElement;
  bool _isCapturing = false;

  @override
  void initState() {
    super.initState();
    _viewCounter++;
    _viewType = 'ecocycle-web-camera-$_viewCounter';

    _videoElement = _jsDocument.callMethod<JSObject>(
      'createElement'.toJS,
      'video'.toJS,
    );
    _videoElement['autoplay'] = true.toJS;
    _videoElement['muted'] = true.toJS;
    _videoElement['playsInline'] = true.toJS;
    _videoElement['srcObject'] = widget.stream;
    final style = _videoElement['style'] as JSObject;
    style['width'] = '100%'.toJS;
    style['height'] = '100%'.toJS;
    style['objectFit'] = 'cover'.toJS;
    style['borderRadius'] = '14px'.toJS;

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _videoElement,
    );
  }

  @override
  void dispose() {
    _videoElement['srcObject'] = null;
    super.dispose();
  }

  Future<void> _captureFrame() async {
    if (_isCapturing) return;
    setState(() => _isCapturing = true);

    try {
      final rawW = (_videoElement['videoWidth'] as JSNumber?)?.toDartInt ?? 0;
      final rawH = (_videoElement['videoHeight'] as JSNumber?)?.toDartInt ?? 0;
      final width = rawW > 0 ? rawW : 1280;
      final height = rawH > 0 ? rawH : 720;

      final canvas = _jsDocument.callMethod<JSObject>(
        'createElement'.toJS,
        'canvas'.toJS,
      );
      canvas['width'] = width.toJS;
      canvas['height'] = height.toJS;

      final ctx = canvas.callMethod<JSObject>(
        'getContext'.toJS,
        '2d'.toJS,
      );
      ctx.callMethodVarArgs<JSAny?>(
        'drawImage'.toJS,
        [_videoElement, 0.toJS, 0.toJS, width.toJS, height.toJS],
      );

      final dataUrl = (canvas.callMethod<JSString>(
        'toDataURL'.toJS,
        'image/jpeg'.toJS,
        0.88.toJS,
      )).toDart;

      final commaIndex = dataUrl.indexOf(',');
      if (commaIndex == -1) {
        if (!mounted) return;
        Navigator.of(context).pop(
          const PhotoPickResult.failure(
            status: PhotoPickStatus.error,
            message: 'Could not read captured frame from browser camera.',
          ),
        );
        return;
      }

      final bytes = Uint8List.fromList(
        base64Decode(dataUrl.substring(commaIndex + 1)),
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        PhotoPickResult.success(
          bytes: bytes,
          fileName: 'ecocycle_web_${DateTime.now().millisecondsSinceEpoch}.jpg',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      Navigator.of(context).pop(
        const PhotoPickResult.failure(
          status: PhotoPickStatus.error,
          message:
              'Failed to capture photo from browser camera. Try Upload Gallery instead.',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.photo_camera_rounded,
                    color: AppColors.primaryGreen,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Camera Capture',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(
                      const PhotoPickResult.cancelled(),
                    ),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: ColoredBox(
                    color: Colors.black,
                    child: HtmlElementView(viewType: _viewType),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).pop(
                        const PhotoPickResult.failure(
                          status: PhotoPickStatus.cameraUnavailable,
                          message:
                              'Switched to image upload fallback from gallery.',
                        ),
                      ),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Use Gallery'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isCapturing ? null : _captureFrame,
                      icon: const Icon(Icons.camera_rounded, size: 18),
                      label: Text(_isCapturing ? 'Capturing...' : 'Capture'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
