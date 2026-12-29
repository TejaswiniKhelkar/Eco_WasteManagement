import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'map_viewport_models.dart';

/// Immutable representation of either a single canonical incident pin or a
/// spatial group of canonical incidents aggregated purely for visual clarity.
///
/// Always counts unique canonical incidents (`incidentCount == incidents.length`)
/// rather than summing citizen `reportCount`, and never merges database records.
@immutable
class IncidentMapCluster {
  const IncidentMapCluster({
    required this.id,
    required this.centerLat,
    required this.centerLon,
    required this.bounds,
    required this.incidents,
  });

  final String id;
  final double centerLat;
  final double centerLon;
  final MapBoundingBox bounds;
  final List<WasteIncidentMarkerItem> incidents;

  LatLng get latLng => LatLng(centerLat, centerLon);
  bool get isCluster => incidents.length > 1;
  int get incidentCount => incidents.length;
  int get totalReportCount =>
      incidents.fold<int>(0, (sum, item) => sum + item.reportCount);
  int get activeCount => incidents.where((item) => !item.isResolved).length;
  int get resolvedCount => incidents.where((item) => item.isResolved).length;
  WasteIncidentMarkerItem get singleIncident => incidents.first;

  /// True when contained incidents occupy essentially the same physical spot
  /// (~<= 15 m), so zooming in further will not separate them cleanly.
  bool get hasCoincidentCoordinates =>
      bounds.latSpan < 0.00015 && bounds.lonSpan < 0.00015;
}

/// Cache key avoiding redundant clustering recalculations across unrelated UI
/// rebuilds when data, toggle state, radius, and effective zoom are unchanged.
@immutable
class ClusterCacheKey {
  const ClusterCacheKey({
    required this.incidentsIdentityHash,
    required this.zoomBucket,
    required this.enabled,
    required this.radiusPixels,
  });

  final int incidentsIdentityHash;
  final int zoomBucket;
  final bool enabled;
  final double radiusPixels;

  @override
  bool operator ==(Object other) {
    return other is ClusterCacheKey &&
        other.incidentsIdentityHash == incidentsIdentityHash &&
        other.zoomBucket == zoomBucket &&
        other.enabled == enabled &&
        other.radiusPixels == radiusPixels;
  }

  @override
  int get hashCode => Object.hash(
        incidentsIdentityHash,
        zoomBucket,
        enabled,
        radiusPixels,
      );
}

/// Fast Web-Mercator screen-space clustering engine over canonical incidents.
abstract final class IncidentClusteringEngine {
  static const double defaultClusterRadiusPixels = 36.0;
  static const double maxClusterZoom = 17.0;

  /// Quantizes zoom to quarter-steps for cache efficiency.
  static int zoomBucketFor(double zoom) {
    final safe = zoom.isFinite ? zoom.clamp(1.0, 22.0) : 14.5;
    return (safe * 4.0).round();
  }

  /// Computes clustering output cleanly without modifying underlying records.
  ///
  /// - Deduplicates input items by canonical `id` and drops invalid coordinates.
  /// - When [enabled] is `false` or `zoom >= maxClusterZoom`, returns singletons.
  /// - Uses grid-bucketed Web-Mercator pixel distance `<= clusterRadiusPixels`
  ///   so large datasets cluster in near-linear time.
  static List<IncidentMapCluster> cluster(
    Iterable<WasteIncidentMarkerItem> items, {
    required double zoom,
    bool enabled = true,
    double clusterRadiusPixels = defaultClusterRadiusPixels,
  }) {
    final canonicalById = <String, WasteIncidentMarkerItem>{};
    for (final item in items) {
      if (item.id.isEmpty || !item.hasValidCoordinates) continue;
      final existing = canonicalById[item.id];
      if (existing == null || item.reportCount > existing.reportCount) {
        canonicalById[item.id] = item;
      }
    }

    if (canonicalById.isEmpty) return const [];

    final uniqueItems = canonicalById.values.toList(growable: false);
    final safeZoom = zoom.isFinite ? zoom.clamp(1.0, 22.0) : 14.5;
    final safeRadius =
        clusterRadiusPixels.isFinite && clusterRadiusPixels > 0
            ? clusterRadiusPixels
            : defaultClusterRadiusPixels;

    if (!enabled || safeZoom >= maxClusterZoom || uniqueItems.length == 1) {
      return uniqueItems
          .map(
            (item) => IncidentMapCluster(
              id: 'pin_${item.id}',
              centerLat: item.latitude,
              centerLon: item.longitude,
              bounds: MapBoundingBox(
                minLat: item.latitude,
                minLon: item.longitude,
                maxLat: item.latitude,
                maxLon: item.longitude,
              ),
              incidents: List<WasteIncidentMarkerItem>.unmodifiable([item]),
            ),
          )
          .toList(growable: false);
    }

    // Convert geographic coordinates into Web-Mercator pixel space at safeZoom.
    final worldPixels = 256.0 * math.pow(2.0, safeZoom).toDouble();
    final radiusSq = safeRadius * safeRadius;
    final pixelCoords = <({double x, double y})>[];
    final grid = <String, List<int>>{};

    for (var i = 0; i < uniqueItems.length; i++) {
      final pt = _latLngToWorldPixel(
        uniqueItems[i].latitude,
        uniqueItems[i].longitude,
        worldPixels,
      );
      pixelCoords.add(pt);
      final gx = (pt.x / safeRadius).floor();
      final gy = (pt.y / safeRadius).floor();
      grid.putIfAbsent('$gx:$gy', () => <int>[]).add(i);
    }

    final visited = List<bool>.filled(uniqueItems.length, false);
    final clusters = <IncidentMapCluster>[];

    for (var i = 0; i < uniqueItems.length; i++) {
      if (visited[i]) continue;
      visited[i] = true;

      final anchor = pixelCoords[i];
      final gx = (anchor.x / safeRadius).floor();
      final gy = (anchor.y / safeRadius).floor();

      final groupIndices = <int>[i];
      for (var dxCell = -1; dxCell <= 1; dxCell++) {
        for (var dyCell = -1; dyCell <= 1; dyCell++) {
          final bucket = grid['${gx + dxCell}:${gy + dyCell}'];
          if (bucket == null) continue;
          for (final candidateIdx in bucket) {
            if (visited[candidateIdx]) continue;
            final other = pixelCoords[candidateIdx];
            final dx = anchor.x - other.x;
            final dy = anchor.y - other.y;
            if ((dx * dx) + (dy * dy) <= radiusSq) {
              visited[candidateIdx] = true;
              groupIndices.add(candidateIdx);
            }
          }
        }
      }

      final groupItems = <WasteIncidentMarkerItem>[];
      var latSum = 0.0;
      var lonSum = 0.0;
      var minLat = uniqueItems[groupIndices.first].latitude;
      var maxLat = minLat;
      var minLon = uniqueItems[groupIndices.first].longitude;
      var maxLon = minLon;

      for (final idx in groupIndices) {
        final item = uniqueItems[idx];
        groupItems.add(item);
        latSum += item.latitude;
        lonSum += item.longitude;
        if (item.latitude < minLat) minLat = item.latitude;
        if (item.latitude > maxLat) maxLat = item.latitude;
        if (item.longitude < minLon) minLon = item.longitude;
        if (item.longitude > maxLon) maxLon = item.longitude;
      }

      final count = groupItems.length;
      final clusterId = count == 1
          ? 'pin_${groupItems.first.id}'
          : 'cluster_${groupItems.first.id}_$count';

      clusters.add(
        IncidentMapCluster(
          id: clusterId,
          centerLat: latSum / count,
          centerLon: lonSum / count,
          bounds: MapBoundingBox(
            minLat: minLat,
            minLon: minLon,
            maxLat: maxLat,
            maxLon: maxLon,
          ),
          incidents: List<WasteIncidentMarkerItem>.unmodifiable(groupItems),
        ),
      );
    }

    return List<IncidentMapCluster>.unmodifiable(clusters);
  }

  /// Determines the progressive next zoom level that helps separate [cluster],
  /// or returns `null` when zooming cannot separate coincident incidents.
  static double? nextExpansionZoom({
    required IncidentMapCluster cluster,
    required double currentZoom,
    double clusterRadiusPixels = defaultClusterRadiusPixels,
  }) {
    if (!cluster.isCluster ||
        cluster.hasCoincidentCoordinates ||
        currentZoom >= maxClusterZoom - 0.25) {
      return null;
    }

    // Try progressive zoom steps up to 17.5 until at least 2 clusters form.
    for (var step = 1.5; step <= 4.5; step += 1.0) {
      final candidateZoom = (currentZoom + step).clamp(3.0, 17.5);
      final expanded = cluster.incidents;
      final subClusters = IncidentClusteringEngine.cluster(
        expanded,
        zoom: candidateZoom,
        enabled: true,
        clusterRadiusPixels: clusterRadiusPixels,
      );
      if (subClusters.length > 1) {
        return math.min(candidateZoom, currentZoom + 2.0);
      }
    }

    return (currentZoom + 1.8).clamp(3.0, maxClusterZoom);
  }

  static ({double x, double y}) _latLngToWorldPixel(
    double lat,
    double lon,
    double worldPixels,
  ) {
    final clampedLat = lat.clamp(-85.05112878, 85.05112878);
    final x = ((lon + 180.0) / 360.0) * worldPixels;
    final sinLat = math.sin(clampedLat * math.pi / 180.0);
    final y = (0.5 - math.log((1.0 + sinLat) / (1.0 - sinLat)) / (4.0 * math.pi)) *
        worldPixels;
    return (x: x, y: y);
  }
}
