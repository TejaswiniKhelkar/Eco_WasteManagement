import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/report_waste_models.dart';
import 'location_service.dart';

/// Mobile / desktop IO implementation backed by `package:geolocator`.
Future<LocationFetchResult> fetchPlatformLocation() async {
  try {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const LocationFetchResult.failure(
        status: LocationStatus.serviceDisabled,
        message:
            'Location services are turned off. Enable GPS in your device settings to continue.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return const LocationFetchResult.failure(
          status: LocationStatus.permissionDenied,
          message:
              'Location permission was denied. Allow location access to tag your waste report.',
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return const LocationFetchResult.failure(
        status: LocationStatus.permissionDeniedForever,
        message:
            'Location permission is permanently denied. Open app settings to allow location access.',
      );
    }

    if (permission == LocationPermission.unableToDetermine) {
      return const LocationFetchResult.failure(
        status: LocationStatus.permissionDenied,
        message:
            'Location permission status could not be determined. Please allow location access to continue.',
      );
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );

    if (!position.latitude.isFinite ||
        !position.longitude.isFinite ||
        position.latitude < -90 ||
        position.latitude > 90 ||
        position.longitude < -180 ||
        position.longitude > 180) {
      return const LocationFetchResult.failure(
        status: LocationStatus.error,
        message: 'Received invalid GPS coordinates. Please try again.',
      );
    }

    final roundedAccuracy =
        position.accuracy.isFinite && position.accuracy >= 0
            ? position.accuracy.round()
            : null;

    return LocationFetchResult.success(
      GpsCoordinates(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: roundedAccuracy,
        areaLabel: roundedAccuracy != null
            ? 'GPS Fix • Accuracy ~${roundedAccuracy}m'
            : 'GPS coordinates locked',
      ),
    );
  } on LocationServiceDisabledException {
    return const LocationFetchResult.failure(
      status: LocationStatus.serviceDisabled,
      message:
          'Location services are turned off. Enable GPS in your device settings to continue.',
    );
  } on PermissionDeniedException {
    return const LocationFetchResult.failure(
      status: LocationStatus.permissionDenied,
      message:
          'Location permission is required to capture your current GPS coordinates.',
    );
  } on TimeoutException {
    return const LocationFetchResult.failure(
      status: LocationStatus.error,
      message:
          'GPS signal timed out. Please step into an open area and try again.',
    );
  } catch (_) {
    return const LocationFetchResult.failure(
      status: LocationStatus.error,
      message: 'Unable to fetch GPS location right now. Please try again.',
    );
  }
}

/// Mobile / desktop IO continuous position stream using `Geolocator.getPositionStream`.
Stream<LocationFetchResult> watchPlatformLocation() {
  late final StreamController<LocationFetchResult> controller;
  StreamSubscription<Position>? sub;

  controller = StreamController<LocationFetchResult>(
    onListen: () {
      try {
        sub = Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 5,
          ),
        ).listen(
          (position) {
            if (!position.latitude.isFinite ||
                !position.longitude.isFinite ||
                position.latitude < -90 ||
                position.latitude > 90 ||
                position.longitude < -180 ||
                position.longitude > 180) {
              return;
            }
            final roundedAccuracy =
                position.accuracy.isFinite && position.accuracy >= 0
                    ? position.accuracy.round()
                    : null;
            controller.add(
              LocationFetchResult.success(
                GpsCoordinates(
                  latitude: position.latitude,
                  longitude: position.longitude,
                  accuracyMeters: roundedAccuracy,
                  areaLabel: roundedAccuracy != null
                      ? 'Live Location • Accuracy ~${roundedAccuracy}m'
                      : 'Live Location active',
                ),
              ),
            );
          },
          onError: (Object error) {
            if (controller.isClosed) return;
            if (error is PermissionDeniedException) {
              controller.add(
                const LocationFetchResult.failure(
                  status: LocationStatus.permissionDenied,
                  message:
                      'Location permission was revoked. Allow access and tap Retry.',
                ),
              );
            } else if (error is LocationServiceDisabledException) {
              controller.add(
                const LocationFetchResult.failure(
                  status: LocationStatus.serviceDisabled,
                  message:
                      'Location services are turned off. Enable GPS and tap Retry.',
                ),
              );
            } else {
              controller.add(
                const LocationFetchResult.failure(
                  status: LocationStatus.error,
                  message:
                      'Location stream interrupted. Tap Retry to reconnect.',
                ),
              );
            }
          },
        );
      } catch (_) {
        if (!controller.isClosed) {
          controller.add(
            const LocationFetchResult.failure(
              status: LocationStatus.error,
              message: 'Unable to start live GPS updates right now.',
            ),
          );
          controller.close();
        }
      }
    },
    onCancel: () async {
      await sub?.cancel();
      sub = null;
    },
  );

  return controller.stream;
}

bool get canOpenNativePlatformSettings => true;

Future<bool> openPlatformAppSettings() => Geolocator.openAppSettings();

Future<bool> openPlatformLocationSettings() =>
    Geolocator.openLocationSettings();
