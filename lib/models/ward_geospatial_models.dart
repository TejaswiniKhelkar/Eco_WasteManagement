import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'ward_analytics_models.dart';

/// Single administrative ancestor or node in a preserved ward hierarchy chain.
@immutable
class WardHierarchyNode {
  const WardHierarchyNode({
    required this.id,
    required this.name,
    required this.level,
    this.code,
  });

  final String id;
  final String name;
  final AdministrativeLevel level;
  final String? code;

  static WardHierarchyNode? tryFromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final name = (json['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return null;
    return WardHierarchyNode(
      id: id,
      name: name,
      level: AdministrativeLevel.fromApiKey(json['level'] as String?),
      code: (json['code'] as String?)?.trim(),
    );
  }
}

/// Validated geographic polygon (outer shell with optional interior holes)
/// representing part or all of a ward boundary (`MultiPolygon`).
@immutable
class WardBoundaryPolygon {
  const WardBoundaryPolygon({
    required this.outerRing,
    this.holes = const [],
  });

  final List<LatLng> outerRing;
  final List<List<LatLng>> holes;

  bool get isValid =>
      WardGeometryEngine.isValidRing(outerRing) &&
      holes.every(WardGeometryEngine.isValidRing);

  double get boundingAreaEstimate {
    if (outerRing.length < 3) return 0;
    var minLat = outerRing.first.latitude;
    var maxLat = outerRing.first.latitude;
    var minLon = outerRing.first.longitude;
    var maxLon = outerRing.first.longitude;
    for (final p in outerRing) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
    }
    return (maxLat - minLat).abs() * (maxLon - minLon).abs();
  }

  /// Approximate planar shoelace area in square degrees (for deterministic
  /// smallest-containing polygon tie-breaking).
  double get approxPolygonArea {
    final outer = WardGeometryEngine.ringShoelaceArea(outerRing);
    var holeSum = 0.0;
    for (final hole in holes) {
      holeSum += WardGeometryEngine.ringShoelaceArea(hole);
    }
    return math.max(0.0, outer - holeSum);
  }

  LatLng? get computedCentroid {
    if (outerRing.isEmpty) return null;
    var latSum = 0.0;
    var lonSum = 0.0;
    final count = _ringVertexCount(outerRing);
    if (count == 0) return null;
    for (var i = 0; i < count; i++) {
      latSum += outerRing[i].latitude;
      lonSum += outerRing[i].longitude;
    }
    return LatLng(latSum / count, lonSum / count);
  }

  static int _ringVertexCount(List<LatLng> ring) {
    if (ring.length >= 2 &&
        ring.first.latitude == ring.last.latitude &&
        ring.first.longitude == ring.last.longitude) {
      return ring.length - 1;
    }
    return ring.length;
  }

  Map<String, dynamic> toGeoJsonPolygon() {
    List<List<double>> serializeRing(List<LatLng> ring) {
      final pts = ring.map((p) => [p.longitude, p.latitude]).toList();
      if (pts.isNotEmpty &&
          (pts.first[0] != pts.last[0] || pts.first[1] != pts.last[1])) {
        pts.add([pts.first[0], pts.first[1]]);
      }
      return pts;
    }

    return {
      'type': 'Polygon',
      'coordinates': [
        serializeRing(outerRing),
        for (final hole in holes) serializeRing(hole),
      ],
    };
  }
}

/// Registered ward with hierarchy metadata, optional polygon geometry,
/// geometry integrity flags, and aggregated incident statistics.
@immutable
class WardBoundaryRecord {
  const WardBoundaryRecord({
    required this.wardId,
    required this.wardName,
    required this.level,
    this.wardCode,
    this.parentId,
    this.city,
    this.village,
    this.area,
    this.centroid,
    this.polygons = const [],
    this.hasBoundary = false,
    this.isGeometryValid = true,
    this.overlappingWardIds = const [],
    this.totalIncidents = 0,
    this.activeIncidents = 0,
    this.verifiedResolvedIncidents = 0,
  });

  final String wardId;
  final String wardName;
  final String? wardCode;
  final AdministrativeLevel level;
  final String? parentId;
  final String? city;
  final String? village;
  final String? area;
  final LatLng? centroid;
  final List<WardBoundaryPolygon> polygons;
  final bool hasBoundary;
  final bool isGeometryValid;
  final List<String> overlappingWardIds;
  final int totalIncidents;
  final int activeIncidents;
  final int verifiedResolvedIncidents;

  bool get hasRenderablePolygons =>
      polygons.isNotEmpty && polygons.every((p) => p.isValid);

  bool get hasOverlaps => overlappingWardIds.isNotEmpty;

  LatLng? get displayLabelPosition =>
      centroid ?? (polygons.isNotEmpty ? polygons.first.computedCentroid : null);

  String? get hierarchySubtitle {
    final parts = <String>[
      if (area != null && area!.isNotEmpty) area!,
      if (village != null && village!.isNotEmpty) village!,
      if (city != null && city!.isNotEmpty) city!,
    ];
    return parts.isEmpty ? null : parts.join(' • ');
  }

  WardBoundaryRecord copyWith({
    List<WardBoundaryPolygon>? polygons,
    bool? hasBoundary,
    bool? isGeometryValid,
    List<String>? overlappingWardIds,
    LatLng? centroid,
  }) {
    return WardBoundaryRecord(
      wardId: wardId,
      wardName: wardName,
      wardCode: wardCode,
      level: level,
      parentId: parentId,
      city: city,
      village: village,
      area: area,
      centroid: centroid ?? this.centroid,
      polygons: polygons ?? this.polygons,
      hasBoundary: hasBoundary ?? this.hasBoundary,
      isGeometryValid: isGeometryValid ?? this.isGeometryValid,
      overlappingWardIds: overlappingWardIds ?? this.overlappingWardIds,
      totalIncidents: totalIncidents,
      activeIncidents: activeIncidents,
      verifiedResolvedIncidents: verifiedResolvedIncidents,
    );
  }

  static WardBoundaryRecord? tryFromRpcJson(Map<String, dynamic> json) {
    final id = (json['ward_id'] as String? ?? json['id'] as String? ?? '').trim();
    final name =
        (json['ward_name'] as String? ?? json['name'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty) return null;

    final cLat = (json['centroid_lat'] as num?)?.toDouble();
    final cLon = (json['centroid_lon'] as num?)?.toDouble();
    final centroid = (cLat != null &&
            cLon != null &&
            WardGeometryEngine.isValidCoordinate(cLat, cLon))
        ? LatLng(cLat, cLon)
        : null;

    final polygons = parseGeoJsonPolygons(json['boundary_geojson']);
    final hasBoundary = json['has_boundary'] == true || polygons.isNotEmpty;
    final overlaps = (json['overlapping_ward_ids'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList(growable: false);

    return WardBoundaryRecord(
      wardId: id,
      wardName: name,
      wardCode: (json['ward_code'] as String? ?? json['code'] as String?)?.trim(),
      level: AdministrativeLevel.fromApiKey(
        json['ward_level'] as String? ?? json['level'] as String?,
      ),
      parentId: (json['parent_id'] as String?)?.trim(),
      city: (json['city'] as String?)?.trim(),
      village: (json['village'] as String?)?.trim(),
      area: (json['area'] as String?)?.trim(),
      centroid: centroid,
      polygons: polygons,
      hasBoundary: hasBoundary,
      isGeometryValid: json['is_geometry_valid'] != false,
      overlappingWardIds: overlaps,
      totalIncidents: ((json['total_incidents'] as num?)?.toInt() ?? 0).clamp(0, 999999),
      activeIncidents: ((json['active_incidents'] as num?)?.toInt() ?? 0).clamp(0, 999999),
      verifiedResolvedIncidents:
          ((json['verified_resolved_incidents'] as num?)?.toInt() ?? 0).clamp(0, 999999),
    );
  }

  /// Parses GeoJSON `Polygon` or `MultiPolygon` coordinates into validated
  /// [WardBoundaryPolygon]s without throwing on malformed input.
  static List<WardBoundaryPolygon> parseGeoJsonPolygons(dynamic raw) {
    if (raw == null) return const [];
    dynamic decoded = raw;
    if (raw is String) {
      try {
        decoded = jsonDecode(raw);
      } catch (_) {
        return const [];
      }
    }
    if (decoded is! Map<String, dynamic>) return const [];
    final type = (decoded['type'] as String? ?? '').trim();
    final coords = decoded['coordinates'];
    if (coords is! List<dynamic>) return const [];

    List<LatLng>? parseRing(dynamic ringRaw) {
      if (ringRaw is! List<dynamic>) return null;
      final points = <LatLng>[];
      for (final item in ringRaw) {
        if (item is! List<dynamic> || item.length < 2) return null;
        final lon = (item[0] as num?)?.toDouble();
        final lat = (item[1] as num?)?.toDouble();
        if (lat == null ||
            lon == null ||
            !WardGeometryEngine.isValidCoordinate(lat, lon)) {
          return null;
        }
        points.add(LatLng(lat, lon));
      }
      return WardGeometryEngine.isValidRing(points) ? points : null;
    }

    WardBoundaryPolygon? parsePolygonCoords(dynamic polyCoords) {
      if (polyCoords is! List<dynamic> || polyCoords.isEmpty) return null;
      final outer = parseRing(polyCoords.first);
      if (outer == null) return null;
      final holes = <List<LatLng>>[];
      for (var i = 1; i < polyCoords.length; i++) {
        final hole = parseRing(polyCoords[i]);
        if (hole == null) return null;
        holes.add(hole);
      }
      return WardBoundaryPolygon(outerRing: outer, holes: holes);
    }

    if (type == 'Polygon') {
      final poly = parsePolygonCoords(coords);
      return poly == null ? const [] : [poly];
    }
    if (type == 'MultiPolygon') {
      final out = <WardBoundaryPolygon>[];
      for (final polyRaw in coords) {
        final poly = parsePolygonCoords(polyRaw);
        if (poly == null) return const [];
        out.add(poly);
      }
      return List<WardBoundaryPolygon>.unmodifiable(out);
    }
    return const [];
  }

  static Map<String, dynamic> toMultiPolygonGeoJson(
    List<WardBoundaryPolygon> polygons,
  ) {
    return {
      'type': 'MultiPolygon',
      'coordinates': [
        for (final poly in polygons) poly.toGeoJsonPolygon()['coordinates'],
      ],
    };
  }
}

/// Outcome status of automatic coordinate -> ward resolution.
enum WardDetectionStatus {
  detected,
  outsideBoundaries,
  unavailable,
  invalidCoordinates,
  error,
}

/// Result returned when resolving captured GPS coordinates against registered
/// municipal ward boundaries.
@immutable
class WardDetectionResult {
  const WardDetectionResult({
    required this.status,
    this.wardId,
    this.wardName,
    this.wardCode,
    this.level,
    this.hierarchy = const [],
    this.isAmbiguousOverlap = false,
    this.overlappingWardNames = const [],
    this.message,
  });

  const WardDetectionResult.outside({
    String message = 'Location is outside registered municipal ward boundaries.',
  }) : this(
          status: WardDetectionStatus.outsideBoundaries,
          message: message,
        );

  const WardDetectionResult.unavailable({
    String message =
        'Automatic ward detection is unavailable until municipal ward boundaries are configured.',
  }) : this(
          status: WardDetectionStatus.unavailable,
          message: message,
        );

  const WardDetectionResult.invalidCoordinates({
    String message = 'Invalid GPS coordinates provided for ward lookup.',
  }) : this(
          status: WardDetectionStatus.invalidCoordinates,
          message: message,
        );

  final WardDetectionStatus status;
  final String? wardId;
  final String? wardName;
  final String? wardCode;
  final AdministrativeLevel? level;
  final List<WardHierarchyNode> hierarchy;
  final bool isAmbiguousOverlap;
  final List<String> overlappingWardNames;
  final String? message;

  bool get isDetected =>
      status == WardDetectionStatus.detected &&
      wardId != null &&
      wardId!.isNotEmpty;

  String? get hierarchyPath {
    if (hierarchy.isEmpty) return null;
    return hierarchy.map((h) => h.name).join(' › ');
  }

  static WardDetectionResult? tryFromRpcJson(Map<String, dynamic> json) {
    final wardId = (json['ward_id'] as String? ?? '').trim();
    final wardName = (json['ward_name'] as String? ?? '').trim();
    if (wardId.isEmpty || wardName.isEmpty) return null;

    final chain = (json['hierarchy_chain'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(WardHierarchyNode.tryFromJson)
        .whereType<WardHierarchyNode>()
        .toList(growable: false);

    return WardDetectionResult(
      status: WardDetectionStatus.detected,
      wardId: wardId,
      wardName: wardName,
      wardCode: (json['ward_code'] as String?)?.trim(),
      level: AdministrativeLevel.fromApiKey(json['ward_level'] as String?),
      hierarchy: List<WardHierarchyNode>.unmodifiable(chain),
      isAmbiguousOverlap: json['is_ambiguous'] == true,
      message: json['is_ambiguous'] == true
          ? 'Point matches overlapping boundaries; assigned most specific ward.'
          : null,
    );
  }
}

enum WardGeospatialFailureKind {
  unauthorized,
  invalidCoordinates,
  invalidGeometry,
  overlappingBoundary,
  notFound,
  rpcNotDeployed,
  offlineOrTimeout,
  serverError,
}

class WardGeospatialException implements Exception {
  const WardGeospatialException({
    required this.kind,
    required this.message,
  });

  final WardGeospatialFailureKind kind;
  final String message;

  @override
  String toString() => message;
}

/// Deterministic geospatial geometry engine handling point-in-polygon with
/// explicit boundary-edge coverage (`ST_Covers` parity), geometry validation,
/// overlap detection, and hierarchy-specific tie-breaking.
abstract final class WardGeometryEngine {
  static const double _boundaryEpsilon = 1e-9;

  static bool isValidCoordinate(double latitude, double longitude) {
    return latitude.isFinite &&
        longitude.isFinite &&
        latitude >= -90.0 &&
        latitude <= 90.0 &&
        longitude >= -180.0 &&
        longitude <= 180.0;
  }

  static int levelSpecificity(AdministrativeLevel level) {
    return switch (level) {
      AdministrativeLevel.street => 1,
      AdministrativeLevel.locality => 2,
      AdministrativeLevel.ward => 3,
      AdministrativeLevel.village => 4,
      AdministrativeLevel.city => 5,
    };
  }

  /// Ensures a ring has >= 3 distinct vertices, finite bounds, and non-zero area.
  static bool isValidRing(List<LatLng> ring) {
    if (ring.length < 3) return false;
    for (final p in ring) {
      if (!isValidCoordinate(p.latitude, p.longitude)) return false;
    }
    return ringShoelaceArea(ring) > 1e-12;
  }

  static double ringShoelaceArea(List<LatLng> ring) {
    if (ring.length < 3) return 0.0;
    var sum = 0.0;
    for (var i = 0; i < ring.length; i++) {
      final p1 = ring[i];
      final p2 = ring[(i + 1) % ring.length];
      sum += (p1.longitude * p2.latitude) - (p2.longitude * p1.latitude);
    }
    return sum.abs() * 0.5;
  }

  static bool isPointOnSegment(LatLng p, LatLng a, LatLng b) {
    final cross = ((p.latitude - a.latitude) * (b.longitude - a.longitude)) -
        ((p.longitude - a.longitude) * (b.latitude - a.latitude));
    if (cross.abs() > _boundaryEpsilon) return false;

    final minLat = math.min(a.latitude, b.latitude) - _boundaryEpsilon;
    final maxLat = math.max(a.latitude, b.latitude) + _boundaryEpsilon;
    final minLon = math.min(a.longitude, b.longitude) - _boundaryEpsilon;
    final maxLon = math.max(a.longitude, b.longitude) + _boundaryEpsilon;
    return p.latitude >= minLat &&
        p.latitude <= maxLat &&
        p.longitude >= minLon &&
        p.longitude <= maxLon;
  }

  /// Checks whether [point] is covered by [ring] (strictly inside OR on edge).
  static bool isPointCoveredByRing(LatLng point, List<LatLng> ring) {
    if (!isValidCoordinate(point.latitude, point.longitude) ||
        ring.length < 3) {
      return false;
    }

    var inside = false;
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final a = ring[i];
      final b = ring[j];
      if (isPointOnSegment(point, a, b)) {
        return true; // Boundary edge counts as covered (PostGIS ST_Covers parity)
      }

      final intersects = ((a.latitude > point.latitude) !=
              (b.latitude > point.latitude)) &&
          (point.longitude <
              ((b.longitude - a.longitude) *
                      (point.latitude - a.latitude) /
                      ((b.latitude - a.latitude) == 0
                          ? 1e-18
                          : (b.latitude - a.latitude))) +
                  a.longitude);
      if (intersects) inside = !inside;
    }
    return inside;
  }

  static bool isPointCoveredByPolygons(
    LatLng point,
    List<WardBoundaryPolygon> polygons,
  ) {
    for (final poly in polygons) {
      if (!poly.isValid) continue;
      if (!isPointCoveredByRing(point, poly.outerRing)) continue;
      var inHole = false;
      for (final hole in poly.holes) {
        // Points strictly inside a hole (and not on hole boundary edge) are excluded.
        if (isPointCoveredByRing(point, hole) &&
            !_isPointOnAnyEdge(point, hole)) {
          inHole = true;
          break;
        }
      }
      if (!inHole) return true;
    }
    return false;
  }

  static bool _isPointOnAnyEdge(LatLng p, List<LatLng> ring) {
    for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      if (isPointOnSegment(p, ring[i], ring[j])) return true;
    }
    return false;
  }

  /// Resolves the best containing ward among [wards], deterministically ranking
  /// finer administrative hierarchy and smaller polygon area first while
  /// flagging ambiguous same-level overlaps.
  static WardDetectionResult detectBestWard({
    required double latitude,
    required double longitude,
    required List<WardBoundaryRecord> wards,
  }) {
    if (!isValidCoordinate(latitude, longitude)) {
      return const WardDetectionResult.invalidCoordinates();
    }

    final wardsWithBoundaries =
        wards.where((w) => w.hasRenderablePolygons).toList(growable: false);
    if (wardsWithBoundaries.isEmpty) {
      return const WardDetectionResult.unavailable();
    }

    final point = LatLng(latitude, longitude);
    final matches = wardsWithBoundaries
        .where((w) => isPointCoveredByPolygons(point, w.polygons))
        .toList();

    if (matches.isEmpty) {
      return const WardDetectionResult.outside();
    }

    matches.sort((a, b) {
      final levelCmp =
          levelSpecificity(a.level).compareTo(levelSpecificity(b.level));
      if (levelCmp != 0) return levelCmp;

      final areaA = a.polygons.fold<double>(
        0.0,
        (sum, p) => sum + p.approxPolygonArea,
      );
      final areaB = b.polygons.fold<double>(
        0.0,
        (sum, p) => sum + p.approxPolygonArea,
      );
      final areaCmp = areaA.compareTo(areaB);
      if (areaCmp != 0) return areaCmp;
      return a.wardId.compareTo(b.wardId);
    });

    final chosen = matches.first;
    final sameLevelOverlaps = matches
        .where((w) => w.level == chosen.level && w.wardId != chosen.wardId)
        .map((w) => w.wardName)
        .toList(growable: false);

    final hierarchy = buildHierarchyChain(chosen, wards);

    return WardDetectionResult(
      status: WardDetectionStatus.detected,
      wardId: chosen.wardId,
      wardName: chosen.wardName,
      wardCode: chosen.wardCode,
      level: chosen.level,
      hierarchy: hierarchy,
      isAmbiguousOverlap: sameLevelOverlaps.isNotEmpty,
      overlappingWardNames: sameLevelOverlaps,
      message: sameLevelOverlaps.isNotEmpty
          ? 'Point lies in overlapping boundaries (${([chosen.wardName, ...sameLevelOverlaps]).join(', ')}).'
          : null,
    );
  }

  /// Reconstructs parent-to-child hierarchy with cycle detection.
  static List<WardHierarchyNode> buildHierarchyChain(
    WardBoundaryRecord leaf,
    List<WardBoundaryRecord> allWards,
  ) {
    final byId = {for (final w in allWards) w.wardId: w};
    final visited = <String>{};
    final chain = <WardHierarchyNode>[];
    WardBoundaryRecord? current = leaf;

    while (current != null &&
        visited.add(current.wardId) &&
        chain.length < 6) {
      chain.add(
        WardHierarchyNode(
          id: current.wardId,
          name: current.wardName,
          level: current.level,
          code: current.wardCode,
        ),
      );
      final pid = current.parentId;
      current = pid != null ? byId[pid] : null;
    }
    return List<WardHierarchyNode>.unmodifiable(chain.reversed);
  }

  /// Checks whether [candidate] polygons intersect/overlap existing [wards] at
  /// [level] (detecting proper segment crossings, contained vertices, or shared interior).
  static List<WardBoundaryRecord> detectOverlappingWards({
    required List<WardBoundaryPolygon> candidate,
    required AdministrativeLevel level,
    required List<WardBoundaryRecord> wards,
    String? excludeWardId,
  }) {
    final overlapping = <WardBoundaryRecord>[];
    for (final existing in wards) {
      if (existing.wardId == excludeWardId) continue;
      if (existing.level != level || !existing.hasRenderablePolygons) continue;
      if (_polygonsOverlap(candidate, existing.polygons)) {
        overlapping.add(existing);
      }
    }
    return List<WardBoundaryRecord>.unmodifiable(overlapping);
  }

  static bool _polygonsOverlap(
    List<WardBoundaryPolygon> aList,
    List<WardBoundaryPolygon> bList,
  ) {
    for (final a in aList) {
      for (final b in bList) {
        // Check strictly interior vertices (excluding shared border edges).
        for (final p in a.outerRing) {
          if (_isStrictlyInsidePolygons(p, [b])) return true;
        }
        for (final p in b.outerRing) {
          if (_isStrictlyInsidePolygons(p, [a])) return true;
        }
        final ca = a.computedCentroid;
        if (ca != null && _isStrictlyInsidePolygons(ca, [b])) return true;
        final cb = b.computedCentroid;
        if (cb != null && _isStrictlyInsidePolygons(cb, [a])) return true;

        // Check proper crossing intersections between outer ring edges.
        if (_segmentsProperlyIntersect(a.outerRing, b.outerRing)) return true;
      }
    }
    return false;
  }

  static bool _isStrictlyInsidePolygons(
    LatLng p,
    List<WardBoundaryPolygon> polys,
  ) {
    for (final poly in polys) {
      if (!isPointCoveredByRing(p, poly.outerRing)) continue;
      if (_isPointOnAnyEdge(p, poly.outerRing)) continue;
      var inHole = false;
      for (final hole in poly.holes) {
        if (isPointCoveredByRing(p, hole)) {
          inHole = true;
          break;
        }
      }
      if (!inHole) return true;
    }
    return false;
  }

  static bool _segmentsProperlyIntersect(List<LatLng> ringA, List<LatLng> ringB) {
    double orient(LatLng p, LatLng q, LatLng r) {
      return ((q.longitude - p.longitude) * (r.latitude - p.latitude)) -
          ((q.latitude - p.latitude) * (r.longitude - p.longitude));
    }

    for (var i = 0; i < ringA.length; i++) {
      final a1 = ringA[i];
      final a2 = ringA[(i + 1) % ringA.length];
      for (var j = 0; j < ringB.length; j++) {
        final b1 = ringB[j];
        final b2 = ringB[(j + 1) % ringB.length];
        final o1 = orient(a1, a2, b1);
        final o2 = orient(a1, a2, b2);
        final o3 = orient(b1, b2, a1);
        final o4 = orient(b1, b2, a2);
        if (((o1 > _boundaryEpsilon && o2 < -_boundaryEpsilon) ||
                (o1 < -_boundaryEpsilon && o2 > _boundaryEpsilon)) &&
            ((o3 > _boundaryEpsilon && o4 < -_boundaryEpsilon) ||
                (o3 < -_boundaryEpsilon && o4 > _boundaryEpsilon))) {
          return true;
        }
      }
    }
    return false;
  }
}
