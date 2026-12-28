import 'dart:async';

import 'package:geocoding/geocoding.dart';

/// Abstraction for converting GPS coordinates into a human-readable address.
abstract interface class GeocodingService {
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  });
}

/// Device-geocoder implementation backed by the `geocoding` package.
class PlacemarkGeocodingService implements GeocodingService {
  const PlacemarkGeocodingService({
    this.geocoding,
  });

  final Geocoding? geocoding;

  @override
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async {
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude < -90 ||
        latitude > 90 ||
        longitude < -180 ||
        longitude > 180) {
      return null;
    }

    try {
      final client = geocoding ?? Geocoding();
      final placemarks = await client
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 6));

      if (placemarks.isEmpty) return null;

      final place = placemarks.first;
      final parts = <String>[];

      void addUnique(String? raw) {
        final trimmed = raw?.trim() ?? '';
        if (trimmed.isEmpty) return;
        if (!parts.any((existing) => existing.toLowerCase() == trimmed.toLowerCase())) {
          parts.add(trimmed);
        }
      }

      addUnique(place.street);
      if ((place.street?.trim() ?? '').isEmpty) {
        addUnique(place.thoroughfare);
      }
      addUnique(place.subLocality);
      addUnique(place.locality);
      addUnique(place.administrativeArea);
      addUnique(place.postalCode);
      if (parts.isEmpty) {
        addUnique(place.name);
      }

      if (parts.isEmpty) return null;
      return parts.join(', ');
    } catch (_) {
      // Gracefully return null when offline or geocoder is unavailable.
      return null;
    }
  }
}
