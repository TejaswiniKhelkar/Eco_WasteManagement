import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/map_heatmap_models.dart';
import '../models/map_viewport_models.dart';
import '../models/report_waste_models.dart';
import 'waste_report_service.dart';

/// Viewport- and zoom-aware heatmap aggregation service for [MapScreen].
abstract interface class MapHeatmapService {
  Future<WasteHeatmapResult> fetchHeatmapCells({
    required MapBoundingBox bounds,
    required double zoom,
    WasteCategory? category,
    int limit = 150,
  });
}

/// Local [WasteReportService]-backed implementation aggregating canonical active
/// incidents strictly within the visible viewport.
class LocalMapHeatmapService implements MapHeatmapService {
  const LocalMapHeatmapService({
    required this.reportService,
  });

  final WasteReportService reportService;

  @override
  Future<WasteHeatmapResult> fetchHeatmapCells({
    required MapBoundingBox bounds,
    required double zoom,
    WasteCategory? category,
    int limit = 150,
  }) async {
    if (!bounds.isValid) {
      return const WasteHeatmapResult(
        cells: [],
        totalActiveIncidents: 0,
        maxCellDensity: 0.0,
        isSupabaseBacked: false,
      );
    }

    final reports = await reportService.fetchReports(
      categoryFilter: category,
    );

    return HeatmapAggregationEngine.aggregateReports(
      reports,
      bounds: bounds,
      zoom: zoom,
      category: category,
      limit: limit,
    );
  }
}

/// Supabase PostGIS RPC-backed implementation calling `get_waste_heatmap_cells`
/// (`migration 0007`) without downloading individual citizen reports.
class SupabaseMapHeatmapService implements MapHeatmapService {
  const SupabaseMapHeatmapService({
    required this.client,
  });

  final SupabaseClient client;

  @override
  Future<WasteHeatmapResult> fetchHeatmapCells({
    required MapBoundingBox bounds,
    required double zoom,
    WasteCategory? category,
    int limit = 150,
  }) async {
    if (!bounds.isValid) {
      throw ArgumentError('Heatmap bounding box coordinates are invalid.');
    }

    if (client.auth.currentUser == null) {
      throw StateError(
        'Sign in is required to fetch active waste heatmap data from Supabase.',
      );
    }

    final safeZoom = zoom.isFinite ? zoom.clamp(1.0, 22.0) : 14.0;
    final safeLimit = limit.clamp(1, 300);

    try {
      final response = await client.rpc(
        'get_waste_heatmap_cells',
        params: {
          'p_min_lat': bounds.minLat,
          'p_min_lon': bounds.minLon,
          'p_max_lat': bounds.maxLat,
          'p_max_lon': bounds.maxLon,
          'p_zoom': safeZoom,
          'p_category': category?.apiKey,
          'p_limit': safeLimit,
        },
      ).timeout(const Duration(seconds: 12));

      final rows = (response as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final cells = <WasteHeatmapCell>[];
      var totalActive = 0;
      var maxDensity = 0.0;

      for (final row in rows) {
        final cell = WasteHeatmapCell.tryParseRpcJson(row);
        if (cell == null) continue;
        cells.add(cell);
        totalActive += cell.activeIncidentCount;
        if (cell.densityScore > maxDensity) {
          maxDensity = cell.densityScore;
        }
      }

      return WasteHeatmapResult(
        cells: List<WasteHeatmapCell>.unmodifiable(cells),
        totalActiveIncidents: totalActive,
        maxCellDensity: maxDensity,
        isSupabaseBacked: true,
        fetchedAt: DateTime.now(),
      );
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST202' || error.code == '42883') {
        throw StateError(
          'Heatmap RPC (migration 0007_waste_heatmap_rpc.sql) is not yet deployed in Supabase.',
        );
      }
      rethrow;
    }
  }
}
