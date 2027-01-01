import 'dart:async';

import 'package:ecocycle/models/map_heatmap_models.dart';
import 'package:ecocycle/models/map_viewport_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/map_heatmap_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/widgets/map/incident_cluster_marker.dart';
import 'package:ecocycle/widgets/reports/waste_map_marker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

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
  const _FixedLocationService();

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async {
    return const LocationFetchResult.success(
      GpsCoordinates(
        latitude: 12.9716,
        longitude: 77.5946,
        accuracyMeters: 15,
      ),
    );
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _RecordingHeatmapService implements MapHeatmapService {
  _RecordingHeatmapService(this.onFetch);

  final Future<WasteHeatmapResult> Function({
    required MapBoundingBox bounds,
    required double zoom,
    WasteCategory? category,
    int limit,
  }) onFetch;

  final List<Map<String, Object?>> calls = [];

  @override
  Future<WasteHeatmapResult> fetchHeatmapCells({
    required MapBoundingBox bounds,
    required double zoom,
    WasteCategory? category,
    int limit = 150,
  }) {
    calls.add({
      'bounds': bounds,
      'zoom': zoom,
      'category': category,
      'limit': limit,
    });
    return onFetch(
      bounds: bounds,
      zoom: zoom,
      category: category,
      limit: limit,
    );
  }
}

void main() {
  group('WasteHeatmapCell validation, parsing, and aggregation', () {
    test('parses valid RPC JSON, rejects invalid coordinates/density, and excludes PII',
        () {
      final valid = WasteHeatmapCell.tryParseRpcJson(const {
        'cell_lat': 12.9720,
        'cell_lon': 77.5950,
        'cell_min_lat': 12.9710,
        'cell_min_lon': 77.5940,
        'cell_max_lat': 12.9730,
        'cell_max_lon': 77.5960,
        'cell_radius_meters': 380.0,
        'active_incident_count': 4,
        'total_report_count': 7,
        'density_score': 4.0,
        'latest_incident_at': '2026-12-28T11:00:00Z',
        // Unexpected sensitive fields must never throw or attach PII:
        'reporter_id': 'secret-uid',
        'reporter_email': 'private@example.com',
        'reporter_phone': '+919876543210',
      });

      expect(valid, isNotNull);
      expect(valid!.activeIncidentCount, 4);
      expect(valid.totalReportCount, 7);
      expect(valid.densityScore, 4.0);
      expect(valid.cellBounds?.isValid, isTrue);

      final invalidLat = WasteHeatmapCell.tryParseRpcJson(const {
        'cell_lat': 95.0,
        'cell_lon': 77.59,
        'cell_radius_meters': 300.0,
        'active_incident_count': 2,
        'density_score': 2.0,
      });
      expect(invalidLat, isNull);

      final invalidDensity = WasteHeatmapCell.tryParseRpcJson(const {
        'cell_lat': 12.97,
        'cell_lon': 77.59,
        'cell_radius_meters': 300.0,
        'active_incident_count': 2,
        'density_score': double.nan,
      });
      expect(invalidDensity, isNull);

      final zeroActive = WasteHeatmapCell.tryParseRpcJson(const {
        'cell_lat': 12.97,
        'cell_lon': 77.59,
        'cell_radius_meters': 300.0,
        'active_incident_count': 0,
        'density_score': 1.0,
      });
      expect(zeroActive, isNull);
    });

    test('excludes resolved incidents and deduplicates citizen reports sharing incidentId',
        () {
      final now = DateTime(2026, 12, 28, 10, 0);
      final reports = [
        WasteReport(
          id: 'R-1',
          incidentId: 'INC-DUP',
          category: WasteCategory.plastic,
          description: 'Plastic accumulation',
          latitude: 12.9716,
          longitude: 77.5946,
          reportedAt: now,
          status: WasteReportStatus.submitted,
        ),
        WasteReport(
          id: 'R-2',
          incidentId: 'INC-DUP',
          category: WasteCategory.plastic,
          description: 'Duplicate citizen report at same site',
          latitude: 12.97162,
          longitude: 77.59462,
          reportedAt: now.add(const Duration(minutes: 5)),
          status: WasteReportStatus.submitted,
        ),
        WasteReport(
          id: 'R-3',
          incidentId: 'INC-RESOLVED',
          category: WasteCategory.organic,
          description: 'Already cleared and verified',
          latitude: 12.9735,
          longitude: 77.5965,
          reportedAt: now,
          status: WasteReportStatus.resolved,
        ),
      ];

      const bounds = MapBoundingBox(
        minLat: 12.95,
        minLon: 77.57,
        maxLat: 12.99,
        maxLon: 77.62,
      );

      final result = HeatmapAggregationEngine.aggregateReports(
        reports,
        bounds: bounds,
        zoom: 14.5,
      );

      expect(result.isEmpty, isFalse);
      expect(result.cells.length, 1);
      expect(result.totalActiveIncidents, 1);
      expect(result.cells.first.activeIncidentCount, 1);
      expect(result.cells.first.totalReportCount, 2);
      expect(result.cells.first.densityScore, 1.0);

      // Resolved-only dataset returns empty without fabricating intensity.
      final resolvedOnly = HeatmapAggregationEngine.aggregateReports(
        [reports.last],
        bounds: bounds,
        zoom: 14.5,
      );
      expect(resolvedOnly.isEmpty, isTrue);
      expect(resolvedOnly.totalActiveIncidents, 0);
    });

    test('performs zoom-dependent aggregation and viewport filtering', () async {
      final now = DateTime(2026, 12, 28, 12, 0);
      final service = LocalMapHeatmapService(
        reportService: SampleWasteReportService(
          seedReports: [
            WasteReport(
              id: 'R-A',
              incidentId: 'INC-A',
              category: WasteCategory.plastic,
              description: 'Spot A',
              latitude: 12.9710,
              longitude: 77.5910,
              reportedAt: now,
              status: WasteReportStatus.submitted,
            ),
            WasteReport(
              id: 'R-B',
              incidentId: 'INC-B',
              category: WasteCategory.plastic,
              description: 'Spot B 600m away',
              latitude: 12.9760,
              longitude: 77.5960,
              reportedAt: now,
              status: WasteReportStatus.inProgress,
            ),
            WasteReport(
              id: 'R-OUT',
              incidentId: 'INC-OUT',
              category: WasteCategory.plastic,
              description: 'Outside viewport',
              latitude: 13.30,
              longitude: 77.90,
              reportedAt: now,
              status: WasteReportStatus.submitted,
            ),
          ],
        ),
      );

      const bounds = MapBoundingBox(
        minLat: 12.96,
        minLon: 77.58,
        maxLat: 12.99,
        maxLon: 77.61,
      );

      final zoomedIn = await service.fetchHeatmapCells(
        bounds: bounds,
        zoom: 15.5,
      );
      expect(zoomedIn.totalActiveIncidents, 2);
      expect(zoomedIn.cells.length, 2);
      expect(zoomedIn.cells.first.radiusMeters, 180.0);

      final zoomedOut = await service.fetchHeatmapCells(
        bounds: bounds,
        zoom: 11.5,
      );
      expect(zoomedOut.totalActiveIncidents, 2);
      expect(zoomedOut.cells.length, 1);
      expect(zoomedOut.cells.first.radiusMeters, 1100.0);
      expect(zoomedOut.cells.first.activeIncidentCount, 2);
    });

    test('uses smooth translucent Blue -> Green -> Orange -> Red intensity gradient',
        () {
      const lowCell = WasteHeatmapCell(
        latitude: 12.97,
        longitude: 77.59,
        radiusMeters: 300,
        activeIncidentCount: 1,
        totalReportCount: 1,
        densityScore: 1,
      );
      const moderateCell = WasteHeatmapCell(
        latitude: 12.97,
        longitude: 77.59,
        radiusMeters: 300,
        activeIncidentCount: 2,
        totalReportCount: 2,
        densityScore: 2,
      );
      const highCell = WasteHeatmapCell(
        latitude: 12.97,
        longitude: 77.59,
        radiusMeters: 300,
        activeIncidentCount: 3,
        totalReportCount: 4,
        densityScore: 3,
      );
      const veryHighCell = WasteHeatmapCell(
        latitude: 12.97,
        longitude: 77.59,
        radiusMeters: 300,
        activeIncidentCount: 4,
        totalReportCount: 6,
        densityScore: 4,
      );

      // Single active incident stays low Blue even when maxDensity == 1.
      expect(
        HeatmapVisualScale.colorForCell(lowCell, maxDensity: 1),
        HeatmapVisualScale.lowBlue,
      );
      expect(
        HeatmapVisualScale.tierForCell(lowCell, maxDensity: 4),
        HeatmapDensityTier.low,
      );
      expect(
        HeatmapVisualScale.colorForCell(moderateCell, maxDensity: 4),
        HeatmapVisualScale.moderateGreen,
      );
      expect(
        HeatmapVisualScale.tierForCell(moderateCell, maxDensity: 4),
        HeatmapDensityTier.moderate,
      );
      expect(
        HeatmapVisualScale.colorForCell(highCell, maxDensity: 4),
        HeatmapVisualScale.highOrange,
      );
      expect(
        HeatmapVisualScale.tierForCell(highCell, maxDensity: 4),
        HeatmapDensityTier.high,
      );
      expect(
        HeatmapVisualScale.colorForCell(veryHighCell, maxDensity: 4),
        HeatmapVisualScale.veryHighRed,
      );
      expect(
        HeatmapVisualScale.tierForCell(veryHighCell, maxDensity: 4),
        HeatmapDensityTier.veryHigh,
      );
      expect(
        HeatmapVisualScale.fillOpacityForCell(veryHighCell, maxDensity: 4),
        lessThanOrEqualTo(0.38),
      );
      expect(
        HeatmapVisualScale.haloOpacityForCell(veryHighCell, maxDensity: 4),
        lessThan(
          HeatmapVisualScale.fillOpacityForCell(veryHighCell, maxDensity: 4),
        ),
      );
    });
  });

  group('MapScreen Task 7B.2A Heatmap UI Integration', () {
    testWidgets('toggles heatmap layer, updates with category filters, and preserves markers',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final recordingService = _RecordingHeatmapService(
        ({
          required bounds,
          required zoom,
          category,
          limit = 150,
        }) async {
          if (category == WasteCategory.paper) {
            return const WasteHeatmapResult(
              cells: [],
              totalActiveIncidents: 0,
              maxCellDensity: 0.0,
              isSupabaseBacked: true,
            );
          }
          return const WasteHeatmapResult(
            cells: [
              WasteHeatmapCell(
                latitude: 12.972,
                longitude: 77.595,
                radiusMeters: 380,
                activeIncidentCount: 3,
                totalReportCount: 4,
                densityScore: 3,
              ),
            ],
            totalActiveIncidents: 3,
            maxCellDensity: 3,
            isSupabaseBacked: true,
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: const _FixedLocationService(),
              mapHeatmapService: recordingService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Heatmap disabled initially: no heatmap requests & only GPS CircleLayer.
      expect(recordingService.calls, isEmpty);
      expect(find.byType(CircleLayer), findsOneWidget);
      expect(find.byType(WasteMapMarker), findsNWidgets(5));

      // Toggle Heatmap ON.
      await tester.tap(find.text('Heatmap'));
      await tester.pumpAndSettle();

      expect(recordingService.calls.length, 1);
      expect(find.byType(CircleLayer), findsNWidgets(2));
      expect(find.byType(WasteMapMarker), findsNWidgets(5));

      // Filter by Paper (only sample item is Resolved -> empty active heatmap).
      await tester.ensureVisible(find.text('Paper'));
      await tester.tap(find.text('Paper'));
      await tester.pumpAndSettle();

      expect(recordingService.calls.last['category'], WasteCategory.paper);
      expect(find.text('No active waste hotspots in this view.'), findsOneWidget);
      expect(find.byType(CircleLayer), findsOneWidget);

      // Toggle Heatmap OFF cleanly restores normal view without heatmap banner.
      await tester.tap(find.text('Heatmap'));
      await tester.pump();
      expect(find.text('No active waste hotspots in this view.'), findsNothing);
    });

    testWidgets('ignores stale heatmap responses and recovers on retry after network error',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final staleCompleter = Completer<WasteHeatmapResult>();
      var callCount = 0;

      final service = _RecordingHeatmapService(
        ({
          required bounds,
          required zoom,
          category,
          limit = 150,
        }) {
          callCount++;
          if (callCount == 1) {
            return staleCompleter.future;
          }
          if (callCount == 2) {
            return SynchronousFuture(
              const WasteHeatmapResult(
                cells: [
                  WasteHeatmapCell(
                    latitude: 12.9716,
                    longitude: 77.5946,
                    radiusMeters: 300,
                    activeIncidentCount: 2,
                    totalReportCount: 2,
                    densityScore: 2,
                  ),
                ],
                totalActiveIncidents: 2,
                maxCellDensity: 2,
                isSupabaseBacked: true,
              ),
            );
          }
          if (callCount == 3) {
            return Future<WasteHeatmapResult>.error(
              Exception('Simulated heatmap RPC timeout'),
            );
          }
          return SynchronousFuture(
            const WasteHeatmapResult(
              cells: [],
              totalActiveIncidents: 0,
              maxCellDensity: 0,
              isSupabaseBacked: true,
            ),
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: const _FixedLocationService(),
              mapHeatmapService: service,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Heatmap'));
      await tester.pump();
      expect(find.text('Loading active waste heatmap...'), findsOneWidget);

      // Apply category filter while initial heatmap fetch is still pending.
      await tester.tap(find.text('Plastic'));
      await tester.pumpAndSettle();
      expect(find.byType(CircleLayer), findsNWidgets(2));

      // Stale request 1 resolves with empty data -> must be ignored.
      staleCompleter.complete(
        const WasteHeatmapResult(
          cells: [],
          totalActiveIncidents: 0,
          maxCellDensity: 0,
          isSupabaseBacked: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CircleLayer), findsNWidgets(2));
      expect(find.text('No active waste hotspots in this view.'), findsNothing);

      // Network failure (call 3) -> shows heatmap error banner + Retry.
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not load active waste heatmap. Tap retry.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry').last);
      await tester.pumpAndSettle();
      expect(find.text('No active waste hotspots in this view.'), findsOneWidget);
    });
  });

  group('MapScreen Task 9C Citizen Density Heatmap Mode', () {
    testWidgets(
        'hides individual markers on normal citizen map, renders active heatmap, and refreshes after saving a report',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final reportService = SampleWasteReportService(
        seedReports: [
          WasteReport(
            id: 'R-INIT',
            incidentId: 'INC-INIT',
            category: WasteCategory.plastic,
            description: 'Initial plastic spot',
            latitude: 12.9716,
            longitude: 77.5946,
            reportedAt: DateTime(2026, 12, 30),
            status: WasteReportStatus.submitted,
          ),
        ],
      );
      final heatmapService = LocalMapHeatmapService(
        reportService: reportService,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              citizenHeatmapMode: true,
              locationService: const _FixedLocationService(),
              reportService: reportService,
              mapHeatmapService: heatmapService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Normal citizen view shows Heatmap immediately and removes individual markers/clustering/status chips.
      expect(find.byType(WasteMapMarker), findsNothing);
      expect(find.byType(IncidentClusterMarker), findsNothing);
      expect(find.text('Cluster'), findsNothing);
      expect(find.text('1 active hotspots • OpenStreetMap'), findsOneWidget);
      expect(find.byType(CircleLayer), findsNWidgets(2));

      // Submitting a new report triggers _reportService.changes and refreshes heatmap density.
      await reportService.submitReport(
        WasteReportDraft(
          category: WasteCategory.organic,
          photo: const ReportPhotoAttachment(
            source: PhotoSource.camera,
            fileName: 'garbage.jpg',
            capturedAtLabel: 'Just now',
          ),
          coordinates: const GpsCoordinates(
            latitude: 12.9760,
            longitude: 77.5980,
          ),
          description: 'New roadside waste',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WasteMapMarker), findsNothing);
      expect(find.text('2 active hotspots • OpenStreetMap'), findsOneWidget);
    });

    testWidgets(
        'shows honest unavailable state instead of fabricated heatmap data when Supabase is not configured',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              citizenHeatmapMode: true,
              locationService: const _FixedLocationService(),
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WasteMapMarker), findsNothing);
      expect(
        find.text(
          'Live heatmap unavailable: configure SUPABASE_URL and SUPABASE_ANON_KEY and sign in.',
        ),
        findsOneWidget,
      );
      // Only the GPS accuracy CircleLayer renders; zero fake heatmap circles.
      expect(find.byType(CircleLayer), findsOneWidget);
    });
  });
}
