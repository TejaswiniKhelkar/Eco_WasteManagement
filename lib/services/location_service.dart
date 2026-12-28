import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/report_waste_models.dart';

/// Outcome status when requesting device GPS coordinates.
enum LocationStatus {
  success,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  error,
}

/// Result returned by [LocationService.fetchCurrentLocation].
class LocationFetchResult {
  const LocationFetchResult._({
    required this.status,
    this.coordinates,
    this.message,
  });

  const LocationFetchResult.success(GpsCoordinates coordinates)
      : this._(
          status: LocationStatus.success,
          coordinates: coordinates,
        );

  const LocationFetchResult.failure({
    required LocationStatus status,
    required String message,
  }) : this._(
          status: status,
          message: message,
        );

  final LocationStatus status;
  final GpsCoordinates? coordinates;
  final String? message;

  bool get isSuccess =>
      status == LocationStatus.success && coordinates != null;
}

/// Abstraction over device GPS services for clean UI decoupling and testing.
abstract interface class LocationService {
  Future<LocationFetchResult> fetchCurrentLocation();

  Future<bool> openAppSettings();

  Future<bool> openLocationSettings();
}

/// Geolocator-backed implementation of [LocationService].
class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async {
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
              ? 'Live GPS • Accuracy ~${roundedAccuracy}m'
              : 'Live GPS coordinates locked',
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

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  @override
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
