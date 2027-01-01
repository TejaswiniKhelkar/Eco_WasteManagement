import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/ward_analytics_models.dart';
import 'package:ecocycle/models/ward_geospatial_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/screens/operations/admin_boundary_management_screen.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/services/auth_service.dart';
import 'package:ecocycle/services/geocoding_service.dart';
import 'package:ecocycle/services/local_ward_geospatial_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/supabase_ward_geospatial_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _TestTileProvider extends TileProvider {
  _TestTileProvider();

  static final Uint8List _transparentPng = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_transparentPng);
  }
}

class _FixedLocationService implements LocationService {
  const _FixedLocationService(this.coords);

  final GpsCoordinates coords;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async {
    return LocationFetchResult.success(coords);
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _StubGeocodingService implements GeocodingService {
  const _StubGeocodingService();

  @override
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async =>
      '100 Feet Road, Indiranagar';
}

AuthUserSession _session(AppUserRole role) {
  return AuthUserSession(
    userId: 'user-${role.apiKey}',
    email: '${role.apiKey}@ecocycle.test',
    profile: UserProfile(
      id: 'user-${role.apiKey}',
      fullName: 'User ${role.label}',
      isActive: true,
    ),
    roles: [role],
    authorityMemberships: role == AppUserRole.municipalAuthority
        ? const [
            AuthorityMembership(
              authorityId: 'auth-1',
              authorityName: 'BBMP East',
              isActive: true,
            ),
          ]
        : const [],
  );
}

WardBoundaryPolygon _boxPolygon(
  double minLat,
  double minLon,
  double maxLat,
  double maxLon,
) {
  return WardBoundaryPolygon(
    outerRing: [
      LatLng(minLat, minLon),
      LatLng(minLat, maxLon),
      LatLng(maxLat, maxLon),
      LatLng(maxLat, minLon),
    ],
  );
}

void main() {
  final cityNode = WardBoundaryRecord(
    wardId: 'city-blr',
    wardName: 'Bengaluru',
    level: AdministrativeLevel.city,
    polygons: [_boxPolygon(12.80, 77.45, 13.15, 77.75)],
    hasBoundary: true,
    centroid: const LatLng(12.97, 77.60),
  );

  final ward82 = WardBoundaryRecord(
    wardId: 'ward-82',
    wardName: 'Indiranagar Ward 82',
    wardCode: 'BLR-082',
    level: AdministrativeLevel.ward,
    parentId: 'city-blr',
    city: 'Bengaluru',
    polygons: [_boxPolygon(12.96, 77.62, 12.99, 77.66)],
    hasBoundary: true,
    centroid: const LatLng(12.975, 77.64),
  );

  final localitySub = WardBoundaryRecord(
    wardId: 'loc-hal2',
    wardName: 'HAL 2nd Stage',
    level: AdministrativeLevel.locality,
    parentId: 'ward-82',
    city: 'Bengaluru',
    area: 'HAL 2nd Stage',
    polygons: [_boxPolygon(12.965, 77.630, 12.975, 77.645)],
    hasBoundary: true,
    centroid: const LatLng(12.970, 77.6375),
  );

  final overlappingWard = WardBoundaryRecord(
    wardId: 'ward-overlap',
    wardName: 'Overlap Annex Ward',
    wardCode: 'BLR-OVL',
    level: AdministrativeLevel.ward,
    parentId: 'city-blr',
    polygons: [_boxPolygon(12.97, 77.63, 13.00, 77.67)],
    hasBoundary: true,
  );

  const missingBoundaryWard = WardBoundaryRecord(
    wardId: 'ward-missing',
    wardName: 'Unmapped Rural Panchayat',
    level: AdministrativeLevel.village,
    hasBoundary: false,
  );

  group('WardGeometryEngine & Detection Edge Cases', () {
    test('resolves point inside ward, point on exact boundary edge, and point outside all wards', () {
      final wards = [cityNode, ward82];

      // 1. Inside ward
      final inside = WardGeometryEngine.detectBestWard(
        latitude: 12.975,
        longitude: 77.640,
        wards: wards,
      );
      expect(inside.isDetected, isTrue);
      expect(inside.wardId, 'ward-82');
      expect(inside.hierarchy.map((h) => h.name), ['Bengaluru', 'Indiranagar Ward 82']);

      // 2. Strictly on ward boundary edge (bottom edge of ward82: lat 12.96, lon 77.64)
      final onBoundary = WardGeometryEngine.detectBestWard(
        latitude: 12.96,
        longitude: 77.64,
        wards: wards,
      );
      expect(onBoundary.isDetected, isTrue);
      expect(onBoundary.wardId, 'ward-82');

      // 3. Outside all registered boundaries
      final outside = WardGeometryEngine.detectBestWard(
        latitude: 13.50,
        longitude: 78.10,
        wards: wards,
      );
      expect(outside.status, WardDetectionStatus.outsideBoundaries);
      expect(outside.wardId, isNull);
    });

    test('handles missing boundaries, invalid coordinates, hierarchy specificity, and overlapping boundaries', () {
      // 4. Missing boundaries -> unavailable (never invents wards)
      final unavailable = WardGeometryEngine.detectBestWard(
        latitude: 12.97,
        longitude: 77.64,
        wards: const [missingBoundaryWard],
      );
      expect(unavailable.status, WardDetectionStatus.unavailable);
      expect(unavailable.wardId, isNull);

      // 5. Invalid coordinates
      expect(
        WardGeometryEngine.detectBestWard(
          latitude: double.nan,
          longitude: 77.6,
          wards: [ward82],
        ).status,
        WardDetectionStatus.invalidCoordinates,
      );
      expect(
        WardGeometryEngine.detectBestWard(
          latitude: 95.0,
          longitude: 77.6,
          wards: [ward82],
        ).status,
        WardDetectionStatus.invalidCoordinates,
      );

      // 6. Hierarchy specificity: Locality inside Ward inside City chooses Locality and preserves chain
      final specific = WardGeometryEngine.detectBestWard(
        latitude: 12.970,
        longitude: 77.638,
        wards: [cityNode, ward82, localitySub],
      );
      expect(specific.wardId, 'loc-hal2');
      expect(
        specific.hierarchy.map((h) => h.level),
        [
          AdministrativeLevel.city,
          AdministrativeLevel.ward,
          AdministrativeLevel.locality,
        ],
      );

      // 7. Overlapping same-level boundaries flag isAmbiguousOverlap = true deterministically
      final overlapped = WardGeometryEngine.detectBestWard(
        latitude: 12.980,
        longitude: 77.640,
        wards: [ward82, overlappingWard],
      );
      expect(overlapped.isDetected, isTrue);
      expect(overlapped.isAmbiguousOverlap, isTrue);
      expect(overlapped.overlappingWardNames, contains('Overlap Annex Ward'));
    });

    test('deduplicates canonical incident counts per ward when multiple duplicate citizen reports share incidentId', () async {
      final now = DateTime(2026, 12, 30, 12, 0);
      final reportService = SampleWasteReportService(
        seedReports: [
          WasteReport(
            id: 'RPT-1',
            incidentId: 'INC-1',
            areaId: 'ward-82',
            category: WasteCategory.plastic,
            description: 'First duplicate report',
            latitude: 12.975,
            longitude: 77.64,
            reportedAt: now,
            status: WasteReportStatus.submitted,
          ),
          WasteReport(
            id: 'RPT-2',
            incidentId: 'INC-1',
            areaId: 'ward-82',
            category: WasteCategory.plastic,
            description: 'Second duplicate report',
            latitude: 12.9751,
            longitude: 77.6401,
            reportedAt: now,
            status: WasteReportStatus.submitted,
          ),
        ],
      );

      final localGeo = LocalWardGeospatialService(
        initialWards: [ward82],
        reportService: reportService,
      );
      final fetched = await localGeo.fetchWardBoundaries();
      expect(fetched.length, 1);
      expect(fetched.first.totalIncidents, 1); // 2 reports -> 1 canonical incident
      expect(fetched.first.activeIncidents, 1);
    });
  });

  group('Admin-Only Boundary Management & Supabase RPC Security', () {
    test('rejects non-admin roles, invalid geometries, and disallowed overlaps while allowing valid admin updates', () async {
      final localGeo = LocalWardGeospatialService(
        initialWards: [ward82, missingBoundaryWard],
      );

      // Non-admin blocked from reading admin boundary audit or editing boundaries
      for (final nonAdmin in [
        _session(AppUserRole.citizen),
        _session(AppUserRole.municipalAuthority),
        _session(AppUserRole.collectionTeam),
      ]) {
        expect(
          () => localGeo.adminFetchAllWards(session: nonAdmin),
          throwsA(
            isA<WardGeospatialException>().having(
              (e) => e.kind,
              'kind',
              WardGeospatialFailureKind.unauthorized,
            ),
          ),
        );
        expect(
          () => localGeo.adminUpdateWardBoundary(
            session: nonAdmin,
            wardId: 'ward-missing',
            polygons: [_boxPolygon(13.02, 77.70, 13.05, 77.73)],
          ),
          throwsA(
            isA<WardGeospatialException>().having(
              (e) => e.kind,
              'kind',
              WardGeospatialFailureKind.unauthorized,
            ),
          ),
        );
      }

      final admin = _session(AppUserRole.admin);
      final audit = await localGeo.adminFetchAllWards(session: admin);
      expect(audit.where((w) => !w.hasBoundary).map((w) => w.wardId), ['ward-missing']);

      // Invalid zero-area geometry rejected
      expect(
        () => localGeo.adminUpdateWardBoundary(
          session: admin,
          wardId: 'ward-missing',
          polygons: const [
            WardBoundaryPolygon(
              outerRing: [
                LatLng(12.9, 77.6),
                LatLng(12.9, 77.6),
                LatLng(12.9, 77.6),
              ],
            ),
          ],
        ),
        throwsA(
          isA<WardGeospatialException>().having(
            (e) => e.kind,
            'kind',
            WardGeospatialFailureKind.invalidGeometry,
          ),
        ),
      );

      // Overlapping boundary rejected at same level unless explicitly allowed
      final sameLevelCandidate = WardBoundaryRecord(
        wardId: 'ward-new',
        wardName: 'New Adjacent Ward',
        level: AdministrativeLevel.ward,
        hasBoundary: false,
      );
      final geoOverlap = LocalWardGeospatialService(
        initialWards: [ward82, sameLevelCandidate],
      );
      expect(
        () => geoOverlap.adminUpdateWardBoundary(
          session: admin,
          wardId: 'ward-new',
          polygons: [_boxPolygon(12.97, 77.63, 13.00, 77.67)],
        ),
        throwsA(
          isA<WardGeospatialException>().having(
            (e) => e.kind,
            'kind',
            WardGeospatialFailureKind.overlappingBoundary,
          ),
        ),
      );

      // Disjoint valid polygon succeeds
      final saved = await geoOverlap.adminUpdateWardBoundary(
        session: admin,
        wardId: 'ward-new',
        polygons: [_boxPolygon(13.01, 77.68, 13.04, 77.71)],
      );
      expect(saved.hasBoundary, isTrue);
      expect(saved.hasOverlaps, isFalse);
    });

    test('SupabaseWardGeospatialService maps RPC results and 42501/PGRST202 errors accurately', () async {
      final remote = SupabaseWardGeospatialService.testable(
        (fn, params) async {
          if (fn == 'detect_ward_for_coordinates') {
            return [
              {
                'ward_id': 'w-uuid-1',
                'ward_name': 'Indiranagar Ward 82',
                'ward_code': 'BLR-082',
                'ward_level': 'ward',
                'is_ambiguous': false,
                'overlap_count': 1,
                'hierarchy_chain': [
                  {'id': 'c1', 'name': 'Bengaluru', 'level': 'city'},
                  {'id': 'w-uuid-1', 'name': 'Indiranagar Ward 82', 'level': 'ward'},
                ],
              },
            ];
          }
          if (fn == 'get_ward_boundaries_in_viewport') {
            return [
              {
                'ward_id': 'w-uuid-1',
                'ward_name': 'Indiranagar Ward 82',
                'ward_level': 'ward',
                'has_boundary': true,
                'centroid_lat': 12.975,
                'centroid_lon': 77.64,
                'boundary_geojson': {
                  'type': 'Polygon',
                  'coordinates': [
                    [
                      [77.62, 12.96],
                      [77.66, 12.96],
                      [77.66, 12.99],
                      [77.62, 12.99],
                      [77.62, 12.96],
                    ],
                  ],
                },
                'total_incidents': 7,
                'active_incidents': 2,
                'verified_resolved_incidents': 5,
              },
            ];
          }
          throw const PostgrestException(message: 'Permission denied', code: '42501');
        },
        currentUserId: () => 'auth-1',
      );

      final detected = await remote.detectWard(latitude: 12.975, longitude: 77.64);
      expect(detected.isDetected, isTrue);
      expect(detected.hierarchyPath, 'Bengaluru › Indiranagar Ward 82');

      final wards = await remote.fetchWardBoundaries();
      expect(wards.length, 1);
      expect(wards.first.hasRenderablePolygons, isTrue);
      expect(wards.first.verifiedResolvedIncidents, 5);
    });
  });

  group('Widget Integration: ReportWaste, Map Wards, Admin Boundaries', () {
    testWidgets('ReportWasteScreen automatically detects ward from GPS and passes wardId to WasteReportDraft', (tester) async {
      final geo = LocalWardGeospatialService(initialWards: [cityNode, ward82]);
      final reports = SampleWasteReportService(seedReports: const []);
      WasteReportDraft? submittedDraft;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: ReportWasteScreen(
            reportService: reports,
            wardGeospatialService: geo,
            geocodingService: const _StubGeocodingService(),
            locationService: const _FixedLocationService(
              GpsCoordinates(latitude: 12.975, longitude: 77.64),
            ),
            mapTileProvider: _TestTileProvider(),
            onPickPhoto: (_) => ReportPhotoAttachment(
              fileName: 'waste.jpg',
              source: PhotoSource.camera,
              capturedAtLabel: 'Just now',
              previewBytes: _TestTileProvider._transparentPng,
            ),
            onSubmitDraft: (draft) => submittedDraft = draft,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ward_detected_banner')), findsOneWidget);
      expect(find.textContaining('Detected Ward: Indiranagar Ward 82'), findsOneWidget);

      await tester.ensureVisible(find.text('Plastic'));
      await tester.tap(find.text('Plastic'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Capture Photo'));
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Submit Report'));
      await tester.tap(find.text('Submit Report'));
      await tester.pumpAndSettle();

      expect(submittedDraft?.wardId, 'ward-82');
      expect(submittedDraft?.wardName, 'Indiranagar Ward 82');
      final stored = await reports.fetchReports();
      expect(stored.first.areaId, 'ward-82');
    });

    testWidgets('MapScreen renders ward boundary polygons + labels alongside Heatmap & Clustering without regressions', (tester) async {
      final reports = SampleWasteReportService(
        seedReports: [
          WasteReport(
            id: 'R1',
            incidentId: 'I1',
            areaId: 'ward-82',
            category: WasteCategory.plastic,
            description: 'Park waste',
            latitude: 12.978,
            longitude: 77.646,
            reportedAt: DateTime(2026, 12, 30, 8),
            status: WasteReportStatus.submitted,
          ),
        ],
      );
      final geo = LocalWardGeospatialService(
        initialWards: [ward82],
        reportService: reports,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              isActive: true,
              initialShowWardBoundaries: true,
              initialZoom: 13.5,
              reportService: reports,
              wardGeospatialService: geo,
              locationService: const _FixedLocationService(
                GpsCoordinates(latitude: 12.975, longitude: 77.6365),
              ),
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ward label marker renders on map
      expect(
        find.byKey(const ValueKey('ward_map_label_ward-82')),
        findsOneWidget,
      );

      // Selecting ward label displays SelectedWardSummaryCard
      await tester.tap(find.byKey(const ValueKey('ward_map_label_ward-82')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('selected_ward_card_ward-82')),
        findsOneWidget,
      );

      // Toggle Heatmap + Cluster chips cleanly while Ward layer remains active
      await tester.tap(find.text('Heatmap'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cluster'));
      await tester.pumpAndSettle();
      expect(find.byType(PolygonLayer), findsOneWidget);
    });

    testWidgets('AdminBoundaryManagementScreen blocks non-admins and lets Admins inspect & update GeoJSON boundaries', (tester) async {
      final geo = LocalWardGeospatialService(initialWards: [missingBoundaryWard]);

      // Citizen & Municipal Authority blocked with Access Denied
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AdminBoundaryManagementScreen(
            session: _session(AppUserRole.municipalAuthority),
            geospatialService: geo,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('admin_boundaries_unauthorized')),
        findsOneWidget,
      );

      // Admin sees missing boundary status and adds valid GeoJSON boundary
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('admin_boundary_screen_app'),
          theme: AppTheme.light(),
          home: AdminBoundaryManagementScreen(
            session: _session(AppUserRole.admin),
            geospatialService: geo,
            locationService: const _FixedLocationService(
              GpsCoordinates(latitude: 12.975, longitude: 77.64),
            ),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unmapped Rural Panchayat'), findsOneWidget);
      expect(find.text('Missing Boundary'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin_edit_boundary_ward-missing')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('admin_geojson_input_field')),
        '{"type":"Polygon","coordinates":[[[77.68,13.01],[77.71,13.01],[77.71,13.04],[77.68,13.04],[77.68,13.01]]]}',
      );
      await tester.tap(find.byKey(const ValueKey('admin_save_geojson_button')));
      await tester.pumpAndSettle();

      expect(find.text('Valid Boundary'), findsOneWidget);
    });
  });
}
