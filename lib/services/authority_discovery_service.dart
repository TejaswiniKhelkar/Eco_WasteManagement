import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/authority_models.dart';

/// Service abstraction for discovering municipal authorities and collection
/// services within a geospatial radius (default 20 km).
abstract interface class AuthorityDiscoveryService {
  Future<List<MunicipalAuthority>> findNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  });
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
    final result = await client.rpc(
      'find_nearby_authorities',
      params: {
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_radius_meters': radiusMeters,
      },
    );

    final rows = (result as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>();

    return rows
        .map(MunicipalAuthority.fromJson)
        .toList(growable: false);
  }
}
