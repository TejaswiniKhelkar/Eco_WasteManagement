import '../models/auth_models.dart';
import '../models/map_viewport_models.dart';
import '../models/ward_geospatial_models.dart';
import 'ward_geospatial_service.dart';
import 'waste_report_service.dart';

/// Deterministic local/demo implementation of [WardGeospatialService].
///
/// Strictly avoids inventing ward boundaries when [initialWards] is empty;
/// when municipal polygons are supplied, performs full geometry validation,
/// `ST_Covers`-equivalent edge-inclusive point lookup, hierarchy resolution,
/// and overlap detection.
class LocalWardGeospatialService implements WardGeospatialService {
  LocalWardGeospatialService({
    List<WardBoundaryRecord> initialWards = const [],
    this.reportService,
  }) : _wards = List<WardBoundaryRecord>.from(initialWards);

  final List<WardBoundaryRecord> _wards;
  final WasteReportService? reportService;

  @override
  Future<WardDetectionResult> detectWard({
    required double latitude,
    required double longitude,
  }) async {
    return WardGeometryEngine.detectBestWard(
      latitude: latitude,
      longitude: longitude,
      wards: _wards,
    );
  }

  @override
  Future<List<WardBoundaryRecord>> fetchWardBoundaries({
    MapBoundingBox? bounds,
    bool includeMissingBoundaries = false,
    int limit = 100,
  }) async {
    if (bounds != null && !bounds.isValid) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.invalidCoordinates,
        message: 'Invalid viewport bounding box.',
      );
    }

    final reports =
        reportService != null ? await reportService!.fetchReports() : const [];

    final filtered = <WardBoundaryRecord>[];
    for (final w in _wards) {
      if (!w.hasRenderablePolygons && !includeMissingBoundaries) {
        continue;
      }
      if (bounds != null && w.hasRenderablePolygons) {
        final intersects = w.polygons.any(
          (poly) => poly.outerRing.any((pt) => bounds.contains(pt.latitude, pt.longitude)) ||
              (w.centroid != null &&
                  bounds.contains(
                    w.centroid!.latitude,
                    w.centroid!.longitude,
                  )),
        );
        if (!intersects) continue;
      }

      // Compute canonical incident stats per ward when reportService provided.
      final canonicalSeen = <String>{};
      var total = w.totalIncidents;
      var active = w.activeIncidents;
      if (reports.isNotEmpty) {
        total = 0;
        active = 0;
        for (final r in reports) {
          if (r.areaId != w.wardId) continue;
          final key = (r.incidentId?.trim().isNotEmpty ?? false)
              ? r.incidentId!.trim()
              : r.id;
          if (!canonicalSeen.add(key)) continue;
          total++;
          if (r.status.apiKey != 'resolved') active++;
        }
      }

      filtered.add(
        WardBoundaryRecord(
          wardId: w.wardId,
          wardName: w.wardName,
          wardCode: w.wardCode,
          level: w.level,
          parentId: w.parentId,
          city: w.city,
          village: w.village,
          area: w.area,
          centroid: w.centroid,
          polygons: w.polygons,
          hasBoundary: w.hasBoundary || w.hasRenderablePolygons,
          isGeometryValid: w.isGeometryValid,
          overlappingWardIds: w.overlappingWardIds,
          totalIncidents: total,
          activeIncidents: active,
          verifiedResolvedIncidents: w.verifiedResolvedIncidents,
        ),
      );
      if (filtered.length >= limit) break;
    }
    return List<WardBoundaryRecord>.unmodifiable(filtered);
  }

  @override
  Future<List<WardBoundaryRecord>> adminFetchAllWards({
    required AuthUserSession session,
  }) async {
    _ensureAdmin(session);
    return List<WardBoundaryRecord>.unmodifiable(
      _wards.map((w) {
        final overlaps = w.hasRenderablePolygons
            ? WardGeometryEngine.detectOverlappingWards(
                candidate: w.polygons,
                level: w.level,
                wards: _wards,
                excludeWardId: w.wardId,
              ).map((o) => o.wardId).toList(growable: false)
            : const <String>[];
        return w.copyWith(
          isGeometryValid: !w.hasBoundary || w.hasRenderablePolygons,
          overlappingWardIds: overlaps,
        );
      }),
    );
  }

  @override
  Future<WardBoundaryRecord> adminUpdateWardBoundary({
    required AuthUserSession session,
    required String wardId,
    required List<WardBoundaryPolygon> polygons,
    bool allowOverlap = false,
  }) async {
    _ensureAdmin(session);
    final idx = _wards.indexWhere((w) => w.wardId == wardId);
    if (idx == -1) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.notFound,
        message: 'Registered ward not found.',
      );
    }
    if (polygons.isEmpty || polygons.any((p) => !p.isValid)) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.invalidGeometry,
        message: 'Invalid ward boundary geometry: polygon vertices or area invalid.',
      );
    }

    final existing = _wards[idx];
    final overlaps = WardGeometryEngine.detectOverlappingWards(
      candidate: polygons,
      level: existing.level,
      wards: _wards,
      excludeWardId: wardId,
    );
    if (!allowOverlap && overlaps.isNotEmpty) {
      throw WardGeospatialException(
        kind: WardGeospatialFailureKind.overlappingBoundary,
        message:
            'Boundary overlaps existing ward(s): ${overlaps.map((o) => o.wardName).join(', ')}',
      );
    }

    final updated = existing.copyWith(
      polygons: List<WardBoundaryPolygon>.unmodifiable(polygons),
      hasBoundary: true,
      isGeometryValid: true,
      overlappingWardIds: overlaps.map((o) => o.wardId).toList(growable: false),
      centroid: polygons.first.computedCentroid,
    );
    _wards[idx] = updated;
    return updated;
  }

  void _ensureAdmin(AuthUserSession session) {
    final err = session.resolveAuthorizationError();
    if (err != null || !session.isSuperAdmin) {
      throw const WardGeospatialException(
        kind: WardGeospatialFailureKind.unauthorized,
        message: 'Only active administrators may manage ward boundaries.',
      );
    }
  }
}
