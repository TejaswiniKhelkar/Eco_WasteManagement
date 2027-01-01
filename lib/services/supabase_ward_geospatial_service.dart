import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/auth_models.dart';
import '../models/map_viewport_models.dart';
import '../models/ward_geospatial_models.dart';
import 'ward_geospatial_service.dart';

typedef GeospatialRpcCaller = Future<dynamic> Function(
  String fn,
  Map<String, dynamic> params,
);

/// Supabase PostGIS RPC implementation of [WardGeospatialService] backed by
/// migration `0013`. Never exposes citizen PII or permits non-admin edits.
class SupabaseWardGeospatialService implements WardGeospatialService {
  const SupabaseWardGeospatialService({
    required SupabaseClient this.client,
    this.requestTimeout = const Duration(seconds: 12),
  })  : _rpcCaller = null,
        _userIdReader = null;

  @visibleForTesting
  const SupabaseWardGeospatialService.testable(
    this._rpcCaller, {
    String? Function()? currentUserId,
    this.requestTimeout = const Duration(seconds: 12),
  })  : client = null,
        _userIdReader = currentUserId;

  final SupabaseClient? client;
  final GeospatialRpcCaller? _rpcCaller;
  final String? Function()? _userIdReader;
  final Duration requestTimeout;

  String? get _currentUserId =>
      _userIdReader != null ? _userIdReader() : client?.auth.currentUser?.id;

  Future<dynamic> _invokeRpc(String fn, [Map<String, dynamic>? params]) {
    final caller = _rpcCaller;
    if (caller != null) return caller(fn, params ?? const {});
    return client!.rpc(fn, params: params);
  }

  @override
  Future<WardDetectionResult> detectWard({
    required double latitude,
    required double longitude,
  }) async {
    if (!WardGeometryEngine.isValidCoordinate(latitude, longitude)) {
      return const WardDetectionResult.invalidCoordinates();
    }
    if (_currentUserId == null) {
      return const WardDetectionResult.unavailable(
        message: 'Sign in required for municipal ward lookup.',
      );
    }

    try {
      final response = await _invokeRpc('detect_ward_for_coordinates', {
        'p_latitude': latitude,
        'p_longitude': longitude,
      }).timeout(requestTimeout);

      final rows = (response as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      if (rows.isEmpty) {
        return const WardDetectionResult.outside();
      }
      final parsed = WardDetectionResult.tryFromRpcJson(rows.first);
      return parsed ?? const WardDetectionResult.outside();
    } on PostgrestException catch (error) {
      final code = (error.code ?? '').trim().toUpperCase();
      if (code == 'PGRST202' || code == '42883') {
        return const WardDetectionResult.unavailable(
          message:
              'Ward detection RPC (migration 0013) is pending deployment.',
        );
      }
      return WardDetectionResult(
        status: WardDetectionStatus.error,
        message: error.message.isNotEmpty
            ? error.message
            : 'Unable to resolve municipal ward for these coordinates.',
      );
    } on TimeoutException {
      return const WardDetectionResult(
        status: WardDetectionStatus.error,
        message: 'Ward detection timed out.',
      );
    } on SocketException {
      return const WardDetectionResult(
        status: WardDetectionStatus.error,
        message: 'Offline: cannot verify ward boundaries.',
      );
    }
  }

  @override
  Future<List<WardBoundaryRecord>> fetchWardBoundaries({
    MapBoundingBox? bounds,
    bool includeMissingBoundaries = false,
    int limit = 100,
  }) async {
    if (_currentUserId == null) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.unauthorized,
        message: 'Authentication required to load ward boundaries.',
      );
    }
    if (bounds != null && !bounds.isValid) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.invalidCoordinates,
        message: 'Invalid viewport bounding box.',
      );
    }

    try {
      final params = <String, dynamic>{
        'p_include_missing_boundaries': includeMissingBoundaries,
        'p_limit': limit.clamp(1, 200),
      };
      if (bounds != null) {
        params['p_min_lat'] = bounds.minLat;
        params['p_min_lon'] = bounds.minLon;
        params['p_max_lat'] = bounds.maxLat;
        params['p_max_lon'] = bounds.maxLon;
      }

      final response =
          await _invokeRpc('get_ward_boundaries_in_viewport', params)
              .timeout(requestTimeout);

      final rows = (response as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();
      final list = <WardBoundaryRecord>[];
      for (final row in rows) {
        final parsed = WardBoundaryRecord.tryFromRpcJson(row);
        if (parsed != null) list.add(parsed);
      }
      return List<WardBoundaryRecord>.unmodifiable(list);
    } on PostgrestException catch (err) {
      throw _mapPostgrestError(err, 'Unable to load ward boundaries.');
    } on TimeoutException {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.offlineOrTimeout,
        message: 'Timed out loading ward boundaries.',
      );
    } on SocketException {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  @override
  Future<List<WardBoundaryRecord>> adminFetchAllWards({
    required AuthUserSession session,
  }) async {
    _ensureAdmin(session);
    try {
      final response =
          await _invokeRpc('admin_list_wards_boundary_status', const {})
              .timeout(requestTimeout);
      final rows = (response as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();
      final list = <WardBoundaryRecord>[];
      for (final row in rows) {
        final parsed = WardBoundaryRecord.tryFromRpcJson(row);
        if (parsed != null) list.add(parsed);
      }
      return List<WardBoundaryRecord>.unmodifiable(list);
    } on PostgrestException catch (err) {
      throw _mapPostgrestError(err, 'Unable to inspect ward boundaries.');
    } on TimeoutException {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.offlineOrTimeout,
        message: 'Timed out loading registered wards.',
      );
    } on SocketException {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  @override
  Future<WardBoundaryRecord> adminUpdateWardBoundary({
    required AuthUserSession session,
    required String wardId,
    required List<WardBoundaryPolygon> polygons,
    bool allowOverlap = false,
  }) async {
    _ensureAdmin(session);
    if (polygons.isEmpty || polygons.any((p) => !p.isValid)) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.invalidGeometry,
        message: 'At least one valid GeoJSON polygon with non-zero area is required.',
      );
    }

    final geojsonText = jsonEncode(
      WardBoundaryRecord.toMultiPolygonGeoJson(polygons),
    );

    try {
      final response = await _invokeRpc('admin_upsert_ward_boundary', {
        'p_ward_id': wardId,
        'p_geojson_text': geojsonText,
        'p_allow_overlap': allowOverlap,
      }).timeout(requestTimeout);

      final parsed = response is Map<String, dynamic>
          ? WardBoundaryRecord.tryFromRpcJson(response)
          : null;
      if (parsed == null) {
        final refreshed = await adminFetchAllWards(session: session);
        return refreshed.firstWhere(
          (w) => w.wardId == wardId,
          orElse: () => throw const WardGeospatialException(
            kind: WardGeospatialFailureKind.notFound,
            message: 'Updated ward not found.',
          ),
        );
      }
      return parsed;
    } on WardGeospatialException {
      rethrow;
    } on PostgrestException catch (err) {
      throw _mapPostgrestError(err, 'Unable to save ward boundary.');
    } on TimeoutException {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.offlineOrTimeout,
        message: 'Timed out saving ward boundary.',
      );
    } on SocketException {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  void _ensureAdmin(AuthUserSession session) {
    final err = session.resolveAuthorizationError();
    if (err != null || !session.isSuperAdmin || _currentUserId == null) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.unauthorized,
        message: 'Only active administrators can manage ward boundaries.',
      );
    }
  }

  WardGeospatialException _mapPostgrestError(
    PostgrestException error,
    String fallback,
  ) {
    final code = (error.code ?? '').trim().toUpperCase();
    final msg = error.message;
    final lower = msg.toLowerCase();

    if (code == '42501' ||
        lower.contains('only active administrators') ||
        lower.contains('permission denied')) {
      return WardGeospatialException(
        kind: WardGeospatialFailureKind.unauthorized,
        message: msg.isNotEmpty ? msg : 'Unauthorized operation.',
      );
    }
    if (code == 'PGRST202' || code == '42883') {
      return const WardGeospatialException(
        kind: WardGeospatialFailureKind.rpcNotDeployed,
        message:
            'Ward geospatial RPCs (migration 0013) are not yet deployed in Supabase.',
      );
    }
    if (lower.contains('overlap')) {
      return WardGeospatialException(
        kind: WardGeospatialFailureKind.overlappingBoundary,
        message: msg,
      );
    }
    if (lower.contains('invalid ward boundary geometry') ||
        lower.contains('geojson') ||
        lower.contains('polygon')) {
      return WardGeospatialException(
        kind: WardGeospatialFailureKind.invalidGeometry,
        message: msg,
      );
    }
    return WardGeospatialException(
      kind: WardGeospatialFailureKind.serverError,
      message: msg.isNotEmpty ? msg : fallback,
    );
  }
}
