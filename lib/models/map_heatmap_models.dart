import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../theme/app_theme.dart';
import 'map_viewport_models.dart';
import 'report_waste_models.dart';
import 'waste_report.dart';

/// Privacy-safe spatial heatmap cell aggregated strictly from canonical active
/// waste incidents.
@immutable
class WasteHeatmapCell {
  const WasteHeatmapCell({
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    required this.activeIncidentCount,
    required this.totalReportCount,
    required this.densityScore,
    this.cellBounds,
    this.latestIncidentAt,
  });

  final double latitude;
  final double longitude;
  final double radiusMeters;
  final int activeIncidentCount;
  final int totalReportCount;
  final double densityScore;
  final MapBoundingBox? cellBounds;
  final DateTime? latestIncidentAt;

  LatLng get latLng => LatLng(latitude, longitude);

  bool get hasValidCoordinates =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90.0 &&
      latitude <= 90.0 &&
      longitude >= -180.0 &&
      longitude <= 180.0;

  bool get hasValidDensity =>
      densityScore.isFinite &&
      densityScore > 0.0 &&
      activeIncidentCount > 0 &&
      radiusMeters.isFinite &&
      radiusMeters > 0.0;

  bool get isValid => hasValidCoordinates && hasValidDensity;

  /// Parses an RPC row into a validated [WasteHeatmapCell], returning `null`
  /// when coordinates or density values are invalid or non-finite, and never
  /// exposing reporter PII keys.
  static WasteHeatmapCell? tryParseRpcJson(Map<String, dynamic> json) {
    final lat = (json['cell_lat'] as num?)?.toDouble() ?? double.nan;
    final lon = (json['cell_lon'] as num?)?.toDouble() ?? double.nan;
    final radius = (json['cell_radius_meters'] as num?)?.toDouble() ?? 300.0;
    final activeCount = (json['active_incident_count'] as num?)?.toInt() ?? 0;
    final reportCount =
        (json['total_report_count'] as num?)?.toInt() ?? activeCount;
    final density = (json['density_score'] as num?)?.toDouble() ??
        activeCount.toDouble();

    MapBoundingBox? bounds;
    final minLat = (json['cell_min_lat'] as num?)?.toDouble();
    final minLon = (json['cell_min_lon'] as num?)?.toDouble();
    final maxLat = (json['cell_max_lat'] as num?)?.toDouble();
    final maxLon = (json['cell_max_lon'] as num?)?.toDouble();
    if (minLat != null &&
        minLon != null &&
        maxLat != null &&
        maxLon != null) {
      final candidate = MapBoundingBox(
        minLat: minLat,
        minLon: minLon,
        maxLat: maxLat,
        maxLon: maxLon,
      );
      if (candidate.isValid) {
        bounds = candidate;
      }
    }

    final cell = WasteHeatmapCell(
      latitude: lat,
      longitude: lon,
      radiusMeters: radius,
      activeIncidentCount: activeCount,
      totalReportCount: reportCount < activeCount ? activeCount : reportCount,
      densityScore: density,
      cellBounds: bounds,
      latestIncidentAt: DateTime.tryParse(
        json['latest_incident_at'] as String? ?? '',
      ),
    );

    return cell.isValid ? cell : null;
  }
}

/// Container for aggregated active-incident heatmap cells within a viewport.
@immutable
class WasteHeatmapResult {
  const WasteHeatmapResult({
    required this.cells,
    required this.totalActiveIncidents,
    required this.maxCellDensity,
    required this.isSupabaseBacked,
    this.fetchedAt,
  });

  final List<WasteHeatmapCell> cells;
  final int totalActiveIncidents;
  final double maxCellDensity;
  final bool isSupabaseBacked;
  final DateTime? fetchedAt;

  bool get isEmpty => cells.isEmpty || totalActiveIncidents <= 0;
}

/// Zoom-aware spatial aggregation helper over local canonical incident records.
///
/// Mirrors the PostGIS grid sizes in `0007_waste_heatmap_rpc.sql`, strictly
/// excludes resolved incidents, and deduplicates multiple citizen reports sharing
/// the same `incidentId`.
abstract final class HeatmapAggregationEngine {
  static ({double cellDeg, double radiusMeters}) resolutionForZoom(
    double zoom,
  ) {
    final safeZoom = zoom.isFinite ? zoom.clamp(1.0, 22.0) : 14.0;
    if (safeZoom >= 15.0) {
      return (cellDeg: 0.0025, radiusMeters: 180.0);
    }
    if (safeZoom >= 13.0) {
      return (cellDeg: 0.006, radiusMeters: 380.0);
    }
    if (safeZoom >= 11.0) {
      return (cellDeg: 0.02, radiusMeters: 1100.0);
    }
    return (cellDeg: 0.06, radiusMeters: 3000.0);
  }

  static WasteHeatmapResult aggregateReports(
    Iterable<WasteReport> reports, {
    required MapBoundingBox bounds,
    required double zoom,
    WasteCategory? category,
    int limit = 150,
  }) {
    if (!bounds.isValid) {
      return const WasteHeatmapResult(
        cells: [],
        totalActiveIncidents: 0,
        maxCellDensity: 0.0,
        isSupabaseBacked: false,
      );
    }

    final safeLimit = limit.clamp(1, 300);

    // Reuse Task 7B.1 canonical viewport filter with resolved incidents excluded.
    final canonicalViewport = ViewportIncidentFilterEngine.buildViewportResult(
      reports,
      bounds: bounds,
      category: category,
      statusFilter: const MapStatusFilter.activeOnly(),
      limit: 500,
      offset: 0,
    );

    if (canonicalViewport.incidents.isEmpty) {
      return WasteHeatmapResult(
        cells: const [],
        totalActiveIncidents: 0,
        maxCellDensity: 0.0,
        isSupabaseBacked: false,
        fetchedAt: DateTime.now(),
      );
    }

    final resolution = resolutionForZoom(zoom);
    final buckets = <String, List<WasteIncidentMarkerItem>>{};

    for (final item in canonicalViewport.incidents) {
      if (!item.hasValidCoordinates || item.isResolved) continue;
      final gx = (item.longitude / resolution.cellDeg).floor();
      final gy = (item.latitude / resolution.cellDeg).floor();
      buckets.putIfAbsent('$gx:$gy', () => <WasteIncidentMarkerItem>[]).add(
            item,
          );
    }

    final cells = <WasteHeatmapCell>[];
    var totalActive = 0;
    var maxDensity = 0.0;

    for (final group in buckets.values) {
      var latSum = 0.0;
      var lonSum = 0.0;
      var minLat = group.first.latitude;
      var maxLat = group.first.latitude;
      var minLon = group.first.longitude;
      var maxLon = group.first.longitude;
      var reportTotal = 0;
      DateTime? latestAt;

      for (final item in group) {
        latSum += item.latitude;
        lonSum += item.longitude;
        if (item.latitude < minLat) minLat = item.latitude;
        if (item.latitude > maxLat) maxLat = item.latitude;
        if (item.longitude < minLon) minLon = item.longitude;
        if (item.longitude > maxLon) maxLon = item.longitude;
        reportTotal += item.reportCount;
        final candidateAt = item.updatedAt ?? item.reportedAt;
        if (candidateAt != null &&
            (latestAt == null || candidateAt.isAfter(latestAt))) {
          latestAt = candidateAt;
        }
      }

      final activeCount = group.length;
      final density = activeCount.toDouble();
      totalActive += activeCount;
      if (density > maxDensity) {
        maxDensity = density;
      }

      cells.add(
        WasteHeatmapCell(
          latitude: latSum / activeCount,
          longitude: lonSum / activeCount,
          radiusMeters: resolution.radiusMeters,
          activeIncidentCount: activeCount,
          totalReportCount: reportTotal,
          densityScore: density,
          cellBounds: MapBoundingBox(
            minLat: minLat,
            minLon: minLon,
            maxLat: maxLat,
            maxLon: maxLon,
          ),
          latestIncidentAt: latestAt,
        ),
      );
    }

    cells.sort((a, b) => b.densityScore.compareTo(a.densityScore));
    final limitedCells = cells.length > safeLimit
        ? cells.sublist(0, safeLimit)
        : cells;

    return WasteHeatmapResult(
      cells: List<WasteHeatmapCell>.unmodifiable(limitedCells),
      totalActiveIncidents: totalActive,
      maxCellDensity: maxDensity,
      isSupabaseBacked: false,
      fetchedAt: DateTime.now(),
    );
  }
}

/// Restrained emerald-to-yellow-to-red color scale keeping street labels
/// readable on standard and satellite tiles.
abstract final class HeatmapVisualScale {
  static Color colorForCell(
    WasteHeatmapCell cell, {
    required double maxDensity,
  }) {
    if (cell.activeIncidentCount <= 1 || maxDensity <= 1.0) {
      return AppColors.primaryGreen;
    }
    final ratio = (cell.densityScore / maxDensity).clamp(0.0, 1.0);
    if (ratio >= 0.65) {
      return AppColors.alertCoral;
    }
    return AppColors.warningAmber;
  }

  static double fillOpacityForCell(
    WasteHeatmapCell cell, {
    required double maxDensity,
  }) {
    if (cell.activeIncidentCount <= 1 || maxDensity <= 1.0) {
      return 0.16;
    }
    final ratio = (cell.densityScore / maxDensity).clamp(0.0, 1.0);
    return 0.18 + (ratio * 0.20);
  }
}
