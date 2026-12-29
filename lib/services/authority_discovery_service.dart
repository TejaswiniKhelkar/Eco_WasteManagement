import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/authority_models.dart';

/// Outcome status for nearby municipal authority discovery queries.
enum AuthorityDiscoveryStatus {
  success,
  notConfigured,
  authRequired,
  invalidCoordinates,
  networkError,
  serviceError,
}

/// Structured response for [AuthorityDiscoveryService.discoverNearbyAuthorities].
@immutable
class AuthorityDiscoveryResult {
  const AuthorityDiscoveryResult({
    required this.status,
    this.authorities = const [],
    this.message,
    this.radiusMeters = 20000,
  });

  const AuthorityDiscoveryResult.success(
    List<MunicipalAuthority> authorities, {
    double radiusMeters = 20000,
  }) : this(
          status: AuthorityDiscoveryStatus.success,
          authorities: authorities,
          radiusMeters: radiusMeters,
        );

  const AuthorityDiscoveryResult.failure({
    required AuthorityDiscoveryStatus status,
    required String message,
    double radiusMeters = 20000,
  }) : this(
          status: status,
          authorities: const [],
          message: message,
          radiusMeters: radiusMeters,
        );

  final AuthorityDiscoveryStatus status;
  final List<MunicipalAuthority> authorities;
  final String? message;
  final double radiusMeters;

  bool get isSuccess => status == AuthorityDiscoveryStatus.success;
}

/// Pure domain helper validating coordinates, enforcing 20 km & authority
/// jurisdiction radius rules, deduplicating by ID, and sorting nearest-first.
abstract final class AuthorityDiscoveryFilter {
  static bool areValidCoordinates(double latitude, double longitude) {
    return latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180;
  }

  /// Normalizes, deduplicates, filters by [radiusMeters] and each authority's
  /// `serviceRadiusKm`, and sorts results nearest-first.
  static List<MunicipalAuthority> process({
    required Iterable<MunicipalAuthority> rawAuthorities,
    required double originLatitude,
    required double originLongitude,
    double radiusMeters = 20000,
  }) {
    if (!areValidCoordinates(originLatitude, originLongitude) ||
        !radiusMeters.isFinite ||
        radiusMeters <= 0) {
      return const [];
    }

    final byId = <String, MunicipalAuthority>{};
    for (final authority in rawAuthorities) {
      final cleanId = authority.id.trim();
      final cleanName = authority.name.trim();
      if (cleanId.isEmpty || cleanName.isEmpty || !authority.isActive) {
        continue;
      }
      if (!authority.hasValidCoordinates) {
        continue;
      }

      final measuredMeters = authority.distanceMeters != null &&
              authority.distanceMeters!.isFinite &&
              authority.distanceMeters! >= 0
          ? authority.distanceMeters!
          : MunicipalAuthority.calculateDistanceMeters(
              fromLatitude: originLatitude,
              fromLongitude: originLongitude,
              toLatitude: authority.latitude,
              toLongitude: authority.longitude,
            );

      final maxAllowedMeters = authority.serviceRadiusKm > 0
          ? (radiusMeters < authority.serviceRadiusKm * 1000.0
              ? radiusMeters
              : authority.serviceRadiusKm * 1000.0)
          : radiusMeters;

      if (measuredMeters > maxAllowedMeters + 0.001) {
        continue;
      }

      final normalized = authority.copyWith(distanceMeters: measuredMeters);
      final existing = byId[cleanId];
      if (existing == null ||
          (existing.distanceMeters ?? double.infinity) > measuredMeters) {
        byId[cleanId] = normalized;
      }
    }

    final sorted = byId.values.toList(growable: false)
      ..sort(
        (a, b) => (a.distanceMeters ?? double.infinity)
            .compareTo(b.distanceMeters ?? double.infinity),
      );

    return sorted;
  }
}

/// Service abstraction for discovering municipal authorities and collection
/// services within a geospatial radius (default 20 km).
abstract interface class AuthorityDiscoveryService {
  Future<List<MunicipalAuthority>> findNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  });

  Future<AuthorityDiscoveryResult> discoverNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  });
}

/// Honest offline/unconfigured service used when Supabase environment keys are
/// not supplied. Never fabricates dummy authorities.
class UnconfiguredAuthorityDiscoveryService implements AuthorityDiscoveryService {
  const UnconfiguredAuthorityDiscoveryService();

  @override
  Future<List<MunicipalAuthority>> findNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  }) async =>
      const [];

  @override
  Future<AuthorityDiscoveryResult> discoverNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  }) async {
    return AuthorityDiscoveryResult.failure(
      status: AuthorityDiscoveryStatus.notConfigured,
      message:
          'Authority lookup requires a configured Supabase backend and authenticated session.',
      radiusMeters: radiusMeters,
    );
  }
}

/// PostGIS-backed implementation calling `public.find_nearby_authorities`.
class SupabaseAuthorityDiscoveryService implements AuthorityDiscoveryService {
  const SupabaseAuthorityDiscoveryService({
    required this.client,
  });

  final SupabaseClient client;

  @override
  Future<List<MunicipalAuthority>> findNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  }) async {
    final result = await discoverNearbyAuthorities(
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
    );
    if (!result.isSuccess) {
      throw StateError(result.message ?? 'Unable to discover nearby authorities.');
    }
    return result.authorities;
  }

  @override
  Future<AuthorityDiscoveryResult> discoverNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  }) async {
    if (!AuthorityDiscoveryFilter.areValidCoordinates(latitude, longitude) ||
        !radiusMeters.isFinite ||
        radiusMeters <= 0) {
      return AuthorityDiscoveryResult.failure(
        status: AuthorityDiscoveryStatus.invalidCoordinates,
        message: 'Valid GPS coordinates are required to search within 20 km.',
        radiusMeters: radiusMeters,
      );
    }

    if (client.auth.currentUser == null) {
      return AuthorityDiscoveryResult.failure(
        status: AuthorityDiscoveryStatus.authRequired,
        message:
            'Sign in to search registered municipal authorities within 20 km.',
        radiusMeters: radiusMeters,
      );
    }

    try {
      final result = await client
          .rpc(
            'find_nearby_authorities',
            params: {
              'p_latitude': latitude,
              'p_longitude': longitude,
              'p_radius_meters': radiusMeters,
            },
          )
          .timeout(const Duration(seconds: 12));

      final rows = (result as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MunicipalAuthority.fromJson);

      final processed = AuthorityDiscoveryFilter.process(
        rawAuthorities: rows,
        originLatitude: latitude,
        originLongitude: longitude,
        radiusMeters: radiusMeters,
      );

      return AuthorityDiscoveryResult.success(
        processed,
        radiusMeters: radiusMeters,
      );
    } on TimeoutException {
      return AuthorityDiscoveryResult.failure(
        status: AuthorityDiscoveryStatus.networkError,
        message:
            'Authority lookup timed out. Check your internet connection and retry.',
        radiusMeters: radiusMeters,
      );
    } on SocketException {
      return AuthorityDiscoveryResult.failure(
        status: AuthorityDiscoveryStatus.networkError,
        message:
            'Internet unavailable. Unable to load registered authorities right now.',
        radiusMeters: radiusMeters,
      );
    } on PostgrestException {
      return AuthorityDiscoveryResult.failure(
        status: AuthorityDiscoveryStatus.serviceError,
        message:
            'Could not query nearby authorities from the server. Please retry shortly.',
        radiusMeters: radiusMeters,
      );
    } catch (_) {
      return AuthorityDiscoveryResult.failure(
        status: AuthorityDiscoveryStatus.serviceError,
        message:
            'Unable to discover nearby authorities right now. Please try again.',
        radiusMeters: radiusMeters,
      );
    }
  }
}
