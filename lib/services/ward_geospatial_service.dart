import '../models/auth_models.dart';
import '../models/map_viewport_models.dart';
import '../models/ward_geospatial_models.dart';

/// Service contract for automatic GPS -> ward detection, viewport ward
/// boundary retrieval, and Admin-only ward boundary geometry management.
abstract interface class WardGeospatialService {
  Future<WardDetectionResult> detectWard({
    required double latitude,
    required double longitude,
  });

  Future<List<WardBoundaryRecord>> fetchWardBoundaries({
    MapBoundingBox? bounds,
    bool includeMissingBoundaries = false,
    int limit = 100,
  });

  Future<List<WardBoundaryRecord>> adminFetchAllWards({
    required AuthUserSession session,
  });

  Future<WardBoundaryRecord> adminUpdateWardBoundary({
    required AuthUserSession session,
    required String wardId,
    required List<WardBoundaryPolygon> polygons,
    bool allowOverlap = false,
  });
}
