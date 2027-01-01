import '../models/report_waste_models.dart';
import 'location_service.dart';

/// Pure-Dart validation and error-mapping helpers for browser Geolocation API
/// responses and permission states.
abstract final class BrowserGeolocationMapper {
  static const int codePermissionDenied = 1;
  static const int codePositionUnavailable = 2;
  static const int codeTimeout = 3;

  static LocationFetchResult insecureContextFailure() {
    return const LocationFetchResult.failure(
      status: LocationStatus.serviceDisabled,
      message:
          'Browser location requires HTTPS (or localhost). Open EcoCycle over HTTPS to enable live location.',
    );
  }

  static LocationFetchResult unsupportedBrowserFailure() {
    return const LocationFetchResult.failure(
      status: LocationStatus.serviceDisabled,
      message:
          'Geolocation is not supported or is disabled in this browser.',
    );
  }

  static LocationFetchResult blockedInBrowserFailure() {
    return const LocationFetchResult.failure(
      status: LocationStatus.permissionDeniedForever,
      message:
          'Location access is blocked for this site in Chrome. Click the tune/lock icon in Chrome\'s address bar to allow Location, then tap Retry.',
    );
  }

  /// Validates coordinates & accuracy from a browser `GeolocationCoordinates`
  /// object, never substituting fake or default coordinates.
  static LocationFetchResult mapCoordinates({
    required double? latitude,
    required double? longitude,
    double? accuracyMeters,
    required bool isLiveStream,
  }) {
    if (latitude == null ||
        longitude == null ||
        !latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90.0 ||
        latitude > 90.0 ||
        longitude < -180.0 ||
        longitude > 180.0) {
      return const LocationFetchResult.failure(
        status: LocationStatus.error,
        message: 'Browser returned invalid GPS coordinates. Please tap Retry.',
      );
    }

    final roundedAccuracy = accuracyMeters != null &&
            accuracyMeters.isFinite &&
            accuracyMeters >= 0
        ? accuracyMeters.round()
        : null;

    final label = isLiveStream
        ? (roundedAccuracy != null
            ? 'Live Location • Accuracy ~${roundedAccuracy}m'
            : 'Live Location active')
        : (roundedAccuracy != null
            ? 'Browser GPS • Accuracy ~${roundedAccuracy}m'
            : 'Browser GPS coordinates locked');

    return LocationFetchResult.success(
      GpsCoordinates(
        latitude: latitude,
        longitude: longitude,
        accuracyMeters: roundedAccuracy,
        areaLabel: label,
      ),
    );
  }

  /// Maps W3C `GeolocationPositionError.code` (`1`, `2`, `3`) combined with
  /// optional `Permissions.query({name: 'geolocation'})` state.
  static LocationFetchResult mapPositionError({
    required int errorCode,
    String? permissionState,
    String? rawMessage,
  }) {
    switch (errorCode) {
      case codePermissionDenied:
        if (permissionState == 'denied') {
          return blockedInBrowserFailure();
        }
        return const LocationFetchResult.failure(
          status: LocationStatus.permissionDenied,
          message:
              'Location permission was denied in Chrome. Allow location access to display your position on the map.',
        );
      case codePositionUnavailable:
        return const LocationFetchResult.failure(
          status: LocationStatus.serviceDisabled,
          message:
              'Your laptop or browser could not determine your location. Check Windows Location Services and try again.',
        );
      case codeTimeout:
        return const LocationFetchResult.failure(
          status: LocationStatus.error,
          message:
              'Browser location request timed out. Ensure Wi-Fi or Windows Location Services are active and tap Retry.',
        );
      default:
        final trimmed = rawMessage?.trim();
        return LocationFetchResult.failure(
          status: LocationStatus.error,
          message: (trimmed != null && trimmed.isNotEmpty)
              ? 'Browser location error: $trimmed'
              : 'Unable to obtain browser location right now. Please tap Retry.',
        );
    }
  }
}
