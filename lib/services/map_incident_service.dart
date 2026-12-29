import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/map_viewport_models.dart';
import '../models/report_waste_models.dart';
import 'waste_report_service.dart';

/// Viewport-based waste incident fetching service for [MapScreen].
abstract interface class MapIncidentService {
  Future<MapViewportResult> fetchViewportIncidents({
    required MapBoundingBox bounds,
    WasteCategory? category,
    MapStatusFilter statusFilter = const MapStatusFilter.all(),
    int limit = 200,
    int offset = 0,
  });
}

/// Local [WasteReportService]-backed implementation used when Supabase is not
/// configured or when tests inject a mock/local [WasteReportService].
class LocalMapIncidentService implements MapIncidentService {
  const LocalMapIncidentService({
    required this.reportService,
  });

  final WasteReportService reportService;

  @override
  Future<MapViewportResult> fetchViewportIncidents({
    required MapBoundingBox bounds,
    WasteCategory? category,
    MapStatusFilter statusFilter = const MapStatusFilter.all(),
    int limit = 200,
    int offset = 0,
  }) async {
    if (!bounds.isValid) {
      return const MapViewportResult(
        incidents: [],
        hasMore: false,
        isSupabaseBacked: false,
      );
    }

    final reports = await reportService.fetchReports(
      categoryFilter: category,
      statusFilter: statusFilter.status,
    );

    return ViewportIncidentFilterEngine.buildViewportResult(
      reports,
      bounds: bounds,
      category: category,
      statusFilter: statusFilter,
      limit: limit,
      offset: offset,
    );
  }
}

/// Supabase PostGIS RPC-backed implementation calling `get_viewport_waste_incidents`
/// (`migration 0006`) without unrestricted client-side table scans.
class SupabaseMapIncidentService implements MapIncidentService {
  const SupabaseMapIncidentService({
    required this.client,
  });

  final SupabaseClient client;

  @override
  Future<MapViewportResult> fetchViewportIncidents({
    required MapBoundingBox bounds,
    WasteCategory? category,
    MapStatusFilter statusFilter = const MapStatusFilter.all(),
    int limit = 200,
    int offset = 0,
  }) async {
    if (!bounds.isValid) {
      throw ArgumentError('Viewport bounding box coordinates are invalid.');
    }

    if (client.auth.currentUser == null) {
      throw StateError(
        'Sign in is required to fetch verified map incidents from Supabase.',
      );
    }

    final safeLimit = limit.clamp(1, 500);
    final safeOffset = offset < 0 ? 0 : offset;

    try {
      // Request safeLimit + 1 so pagination knows accurately whether more rows exist.
      final response = await client.rpc(
        'get_viewport_waste_incidents',
        params: {
          'p_min_lat': bounds.minLat,
          'p_min_lon': bounds.minLon,
          'p_max_lat': bounds.maxLat,
          'p_max_lon': bounds.maxLon,
          'p_category': category?.apiKey,
          'p_status': statusFilter.status?.apiKey,
          'p_include_resolved': statusFilter.includeResolved,
          'p_limit': (safeLimit + 1).clamp(1, 500),
          'p_offset': safeOffset,
        },
      ).timeout(const Duration(seconds: 12));

      final rows = (response as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final parsed = rows
          .map(WasteIncidentMarkerItem.fromRpcJson)
          .where((item) => item.id.isNotEmpty && item.hasValidCoordinates)
          .toList(growable: false);

      final hasMore = parsed.length > safeLimit;
      final page = hasMore
          ? parsed.sublist(0, safeLimit)
          : parsed;

      return MapViewportResult(
        incidents: List<WasteIncidentMarkerItem>.unmodifiable(page),
        hasMore: hasMore,
        isSupabaseBacked: true,
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' || error.code == '42883') {
        throw StateError(
          'Viewport RPC (migration 0006_viewport_waste_incidents_rpc.sql) is not yet deployed in Supabase.',
        );
      }
      rethrow;
    }
  }
}
