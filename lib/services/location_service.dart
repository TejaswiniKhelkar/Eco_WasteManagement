import 'dart:async';

import '../models/report_waste_models.dart';
import 'location_service_io.dart'
    if (dart.library.js_interop) 'location_service_web.dart' as platform;

/// Outcome status when requesting device or browser GPS coordinates.
enum LocationStatus {
  success,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  error,
}

/// Result returned by [LocationService.fetchCurrentLocation] or [LiveLocationService.watchLocation].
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

/// Extended live stream and platform-capability contract separated cleanly so
/// web and mobile platforms can expose genuine continuous browser/device watches
/// and accurate settings capabilities without breaking existing [LocationService] doubles.
abstract interface class LiveLocationService implements LocationService {
  /// Whether platform-native app/location settings intents are available.
  /// `true` on mobile platforms; `false` in desktop web browsers.
  bool get canOpenPlatformSettings;

  /// Emits genuine position updates and permission/stream failures until cancelled.
  Stream<LocationFetchResult> watchLocation();
}

/// Platform-separated implementation of [LocationService] and [LiveLocationService].
///
/// Uses real W3C Browser Geolocation + Permissions API (`location_service_web.dart`)
/// on Flutter Web / Chrome, and `package:geolocator` (`location_service_io.dart`)
/// on Android, iOS, and desktop IO targets.
class GeolocatorLocationService implements LiveLocationService {
  const GeolocatorLocationService();

  @override
  bool get canOpenPlatformSettings => platform.canOpenNativePlatformSettings;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() =>
      platform.fetchPlatformLocation();

  @override
  Stream<LocationFetchResult> watchLocation() =>
      platform.watchPlatformLocation();

  @override
  Future<bool> openAppSettings() => platform.openPlatformAppSettings();

  @override
  Future<bool> openLocationSettings() => platform.openPlatformLocationSettings();
}
