import 'dart:async';
import 'dart:js_interop';

import 'browser_geolocation_mapper.dart';
import 'location_service.dart';

@JS('window')
external _JsWindow get _jsWindow;

extension type _JsWindow._(JSObject _) implements JSObject {
  external bool get isSecureContext;
  external _JsNavigator get navigator;
}

extension type _JsNavigator._(JSObject _) implements JSObject {
  external _JsGeolocation? get geolocation;
  external _JsPermissions? get permissions;
}

extension type _JsPermissions._(JSObject _) implements JSObject {
  external JSPromise<_JsPermissionStatus> query(JSObject descriptor);
}

extension type _JsPermissionStatus._(JSObject _) implements JSObject {
  external String get state;
}

extension type _JsGeolocation._(JSObject _) implements JSObject {
  external void getCurrentPosition(
    JSFunction successCallback,
    JSFunction errorCallback,
    JSObject options,
  );
  external int watchPosition(
    JSFunction successCallback,
    JSFunction errorCallback,
    JSObject options,
  );
  external void clearWatch(int watchId);
}

extension type _JsGeolocationPosition._(JSObject _) implements JSObject {
  external _JsGeolocationCoordinates get coords;
}

extension type _JsGeolocationCoordinates._(JSObject _) implements JSObject {
  external double get latitude;
  external double get longitude;
  external double? get accuracy;
}

extension type _JsGeolocationPositionError._(JSObject _) implements JSObject {
  external int get code;
  external String get message;
}

Future<String?> _queryBrowserPermissionState() async {
  try {
    final permissions = _jsWindow.navigator.permissions;
    if (permissions == null) return null;
    final descriptor = {'name': 'geolocation'}.jsify();
    if (descriptor == null) return null;
    final status = await permissions.query(descriptor as JSObject).toDart;
    return status.state;
  } catch (_) {
    return null;
  }
}

JSObject _positionOptions({
  required bool enableHighAccuracy,
  required int timeoutMs,
  required int maximumAgeMs,
}) {
  return {
    'enableHighAccuracy': enableHighAccuracy,
    'timeout': timeoutMs,
    'maximumAge': maximumAgeMs,
  }.jsify()! as JSObject;
}

/// Real Web Browser Geolocation API (`navigator.geolocation` +
/// `navigator.permissions`) implementation cleanly separated from mobile code.
Future<LocationFetchResult> fetchPlatformLocation() async {
  final geolocation = _jsWindow.navigator.geolocation;
  if (geolocation == null) {
    return BrowserGeolocationMapper.unsupportedBrowserFailure();
  }
  if (!_jsWindow.isSecureContext) {
    return BrowserGeolocationMapper.insecureContextFailure();
  }

  final preCheckState = await _queryBrowserPermissionState();
  if (preCheckState == 'denied') {
    return BrowserGeolocationMapper.blockedInBrowserFailure();
  }

  final completer = Completer<LocationFetchResult>();

  try {
    geolocation.getCurrentPosition(
      ((_JsGeolocationPosition pos) {
        if (completer.isCompleted) return;
        final coords = pos.coords;
        completer.complete(
          BrowserGeolocationMapper.mapCoordinates(
            latitude: coords.latitude,
            longitude: coords.longitude,
            accuracyMeters: coords.accuracy,
            isLiveStream: false,
          ),
        );
      }).toJS,
      ((_JsGeolocationPositionError err) {
        if (completer.isCompleted) return;
        final code = err.code;
        final message = err.message;
        _queryBrowserPermissionState().then((currentPerm) {
          if (completer.isCompleted) return;
          completer.complete(
            BrowserGeolocationMapper.mapPositionError(
              errorCode: code,
              permissionState: currentPerm ?? preCheckState,
              rawMessage: message,
            ),
          );
        });
      }).toJS,
      _positionOptions(
        enableHighAccuracy: true,
        timeoutMs: 15000,
        maximumAgeMs: 5000,
      ),
    );
  } catch (_) {
    if (!completer.isCompleted) {
      completer.complete(
        const LocationFetchResult.failure(
          status: LocationStatus.error,
          message: 'Unable to invoke browser geolocation.',
        ),
      );
    }
  }

  return completer.future.timeout(
    const Duration(seconds: 18),
    onTimeout: () => BrowserGeolocationMapper.mapPositionError(
      errorCode: BrowserGeolocationMapper.codeTimeout,
    ),
  );
}

/// Real continuous Web Browser `navigator.geolocation.watchPosition` stream,
/// reliably invoking `clearWatch(watchId)` on stream cancellation/disposal.
Stream<LocationFetchResult> watchPlatformLocation() {
  int? watchId;
  var cancelled = false;
  late final StreamController<LocationFetchResult> controller;

  void clearBrowserWatch() {
    final id = watchId;
    watchId = null;
    if (id != null) {
      try {
        _jsWindow.navigator.geolocation?.clearWatch(id);
      } catch (_) {
        // Ignore cleanup failures during page teardown.
      }
    }
  }

  controller = StreamController<LocationFetchResult>(
    onListen: () async {
      final geolocation = _jsWindow.navigator.geolocation;
      if (geolocation == null) {
        if (!controller.isClosed) {
          controller.add(BrowserGeolocationMapper.unsupportedBrowserFailure());
          await controller.close();
        }
        return;
      }
      if (!_jsWindow.isSecureContext) {
        if (!controller.isClosed) {
          controller.add(BrowserGeolocationMapper.insecureContextFailure());
          await controller.close();
        }
        return;
      }

      final preCheckState = await _queryBrowserPermissionState();
      if (cancelled || controller.isClosed) return;
      if (preCheckState == 'denied') {
        controller.add(BrowserGeolocationMapper.blockedInBrowserFailure());
        await controller.close();
        return;
      }

      try {
        watchId = geolocation.watchPosition(
          ((_JsGeolocationPosition pos) {
            if (cancelled || controller.isClosed) return;
            final coords = pos.coords;
            controller.add(
              BrowserGeolocationMapper.mapCoordinates(
                latitude: coords.latitude,
                longitude: coords.longitude,
                accuracyMeters: coords.accuracy,
                isLiveStream: true,
              ),
            );
          }).toJS,
          ((_JsGeolocationPositionError err) {
            if (cancelled || controller.isClosed) return;
            final code = err.code;
            final message = err.message;
            _queryBrowserPermissionState().then((perm) {
              if (cancelled || controller.isClosed) return;
              controller.add(
                BrowserGeolocationMapper.mapPositionError(
                  errorCode: code,
                  permissionState: perm ?? preCheckState,
                  rawMessage: message,
                ),
              );
            });
          }).toJS,
          _positionOptions(
            enableHighAccuracy: true,
            timeoutMs: 20000,
            maximumAgeMs: 5000,
          ),
        );
      } catch (_) {
        if (!cancelled && !controller.isClosed) {
          controller.add(
            const LocationFetchResult.failure(
              status: LocationStatus.error,
              message: 'Unable to watch browser position updates.',
            ),
          );
          await controller.close();
        }
      }
    },
    onCancel: () {
      cancelled = true;
      clearBrowserWatch();
    },
  );

  return controller.stream;
}

bool get canOpenNativePlatformSettings => false;

Future<bool> openPlatformAppSettings() async => false;

Future<bool> openPlatformLocationSettings() async => false;
