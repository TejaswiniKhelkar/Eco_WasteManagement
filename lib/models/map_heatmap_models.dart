import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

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

enum HeatmapDensityTier {
  low('Low'),
  moderate('Moderate'),
  high('High'),
  veryHigh('Very High');

  const HeatmapDensityTier(this.label);

  final String label;
}

/// Translucent Blue → Green → Yellow/Orange → Red density color gradient driven
/// strictly by aggregated canonical active incident counts (`densityScore`),
/// never arbitrary random weights or invented quantities.
abstract final class HeatmapVisualScale {
  static const Color lowBlue = Color(0xFF2563EB);
  static const Color moderateGreen = Color(0xFF16A34A);
  static const Color highOrange = Color(0xFFF59E0B);
  static const Color veryHighRed = Color(0xFFDC2626);

  /// Normalizes actual canonical incident density onto `[0.0, 1.0]` using a
  /// minimum baseline peak of `4.0` active incidents per spatial cell so an
  /// isolated single incident stays in the low (Blue) band rather than turning
  /// red prematurely.
  static double normalizedIntensity(
    WasteHeatmapCell cell, {
    required double maxDensity,
  }) {
    final safeMax = maxDensity.isFinite && maxDensity > 0 ? maxDensity : 4.0;
    final baselineMax = math.max(safeMax, 4.0);
    final score = cell.densityScore.isFinite && cell.densityScore > 0
        ? cell.densityScore
        : cell.activeIncidentCount.toDouble();
    return (score / baselineMax).clamp(0.0, 1.0);
  }

  static HeatmapDensityTier tierForCell(
    WasteHeatmapCell cell, {
    required double maxDensity,
  }) {
    final t = normalizedIntensity(cell, maxDensity: maxDensity);
    if (t <= 0.30) return HeatmapDensityTier.low;
    if (t <= 0.58) return HeatmapDensityTier.moderate;
    if (t <= 0.84) return HeatmapDensityTier.high;
    return HeatmapDensityTier.veryHigh;
  }

  static Color colorForCell(
    WasteHeatmapCell cell, {
    required double maxDensity,
  }) {
    final t = normalizedIntensity(cell, maxDensity: maxDensity);
    if (t <= 0.25) {
      return lowBlue;
    }
    if (t <= 0.50) {
      return Color.lerp(lowBlue, moderateGreen, (t - 0.25) / 0.25) ??
          moderateGreen;
    }
    if (t <= 0.75) {
      return Color.lerp(moderateGreen, highOrange, (t - 0.50) / 0.25) ??
          highOrange;
    }
    return Color.lerp(highOrange, veryHighRed, (t - 0.75) / 0.25) ??
        veryHighRed;
  }

  static double fillOpacityForCell(
    WasteHeatmapCell cell, {
    required double maxDensity,
  }) {
    final t = normalizedIntensity(cell, maxDensity: maxDensity);
    return (0.18 + (t * 0.20)).clamp(0.18, 0.38);
  }

  static double haloOpacityForCell(
    WasteHeatmapCell cell, {
    required double maxDensity,
  }) {
    return (fillOpacityForCell(cell, maxDensity: maxDensity) * 0.42)
        .clamp(0.07, 0.16);
  }
}
