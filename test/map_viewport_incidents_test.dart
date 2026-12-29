import 'dart:async';

import 'package:ecocycle/models/map_viewport_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/map_incident_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/widgets/map/map_status_filter_sheet.dart';
import 'package:ecocycle/widgets/reports/waste_map_marker.dart';
import 'package:ecocycle/widgets/reports/waste_report_details_card.dart';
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
        accuracyMeters: 12,
      ),
    );
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _RecordingMapIncidentService implements MapIncidentService {
  _RecordingMapIncidentService({
    required this.onFetch,
  });

  final Future<MapViewportResult> Function({
    required MapBoundingBox bounds,
    WasteCategory? category,
    MapStatusFilter statusFilter,
    int limit,
    int offset,
  }) onFetch;

  final List<Map<String, Object?>> recordedCalls = [];

  @override
  Future<MapViewportResult> fetchViewportIncidents({
    required MapBoundingBox bounds,
    WasteCategory? category,
    MapStatusFilter statusFilter = const MapStatusFilter.all(),
    int limit = 200,
    int offset = 0,
  }) {
    recordedCalls.add({
      'bounds': bounds,
      'category': category,
      'statusFilter': statusFilter,
      'limit': limit,
      'offset': offset,
    });
    return onFetch(
      bounds: bounds,
      category: category,
      statusFilter: statusFilter,
      limit: limit,
      offset: offset,
    );
  }
}

void main() {
  group('Viewport models, coordinate validation, canonical grouping, privacy', () {
    test('MapBoundingBox validates bounds and detects meaningful viewport shift', () {
      const valid = MapBoundingBox(
        minLat: 12.90,
        minLon: 77.50,
        maxLat: 13.00,
        maxLon: 77.60,
      );
      const invalidRange = MapBoundingBox(
        minLat: 13.10,
        minLon: 77.50,
        maxLat: 13.00,
        maxLon: 77.60,
      );
      const invalidNan = MapBoundingBox(
        minLat: double.nan,
        minLon: 77.50,
        maxLat: 13.00,
        maxLon: 77.60,
      );
      const tinyJitter = MapBoundingBox(
        minLat: 12.901,
        minLon: 77.501,
        maxLat: 13.001,
        maxLon: 77.601,
      );
      const significantPan = MapBoundingBox(
        minLat: 12.93,
        minLon: 77.53,
        maxLat: 13.03,
        maxLon: 77.63,
      );

      expect(valid.isValid, isTrue);
      expect(valid.contains(12.9716, 77.5946), isTrue);
      expect(valid.contains(13.05, 77.55), isFalse);
      expect(invalidRange.isValid, isFalse);
      expect(invalidNan.isValid, isFalse);
      expect(tinyJitter.hasMeaningfulShiftFrom(valid), isFalse);
      expect(significantPan.hasMeaningfulShiftFrom(valid), isTrue);
    });

    test('parses actual backend incident JSON and excludes any PII fields', () {
      final parsed = WasteIncidentMarkerItem.fromRpcJson(const {
        'id': 'inc-uuid-001',
        'primary_category': 'e_waste',
        'status': 'in_progress',
        'report_count': 4,
        'latitude': 12.9721,
        'longitude': 77.5955,
        'address_text': 'Indiranagar 100ft Rd',
        'ward_id': 'ward-82',
        'reported_at': '2026-12-28T08:30:00Z',
        'updated_at': '2026-12-28T11:15:00Z',
        // Unexpected sensitive keys that must never leak into client model:
        'reporter_id': 'secret-user-uuid',
        'reporter_email': 'citizen@example.com',
        'reporter_phone': '+919876543210',
        'assigned_authority_id': 'auth-internal-uuid',
      });

      expect(parsed.id, 'inc-uuid-001');
      expect(parsed.category, WasteCategory.eWaste);
      expect(parsed.status, WasteReportStatus.inProgress);
      expect(parsed.reportCount, 4);
      expect(parsed.hasValidCoordinates, isTrue);
      expect(parsed.addressText, 'Indiranagar 100ft Rd');

      final details = parsed.toDetailsReport();
      expect(details.reporterId, isNull);
      expect(details.description, contains('4 citizen reports'));
      expect(details.description, isNot(contains('citizen@example.com')));
      expect(details.description, isNot(contains('9876543210')));
      expect(details.description, isNot(contains('secret-user-uuid')));
    });

    test('deduplicates multiple citizen reports sharing incidentId and filters invalid coords/bounds', () async {
      final now = DateTime(2026, 12, 28, 10, 0);
      final service = SampleWasteReportService(
        seedReports: [
          WasteReport(
            id: 'RPT-1',
            incidentId: 'INC-SAME',
            reporterId: 'user-a',
            category: WasteCategory.plastic,
            description: 'Plastic pile near bus bay',
            latitude: 12.9716,
            longitude: 77.5946,
            reportedAt: now,
            status: WasteReportStatus.submitted,
            locationLabel: 'Main Bus Stand',
          ),
          WasteReport(
            id: 'RPT-2',
            incidentId: 'INC-SAME',
            reporterId: 'user-b',
            category: WasteCategory.plastic,
            description: 'Second report for same pile',
            latitude: 12.97165,
            longitude: 77.59465,
            reportedAt: now.add(const Duration(minutes: 15)),
            status: WasteReportStatus.submitted,
          ),
          WasteReport(
            id: 'RPT-3',
            category: WasteCategory.paper,
            description: 'Resolved outside viewport',
            latitude: 13.50,
            longitude: 78.20,
            reportedAt: now,
            status: WasteReportStatus.resolved,
          ),
          WasteReport(
            id: 'RPT-4',
            category: WasteCategory.organic,
            description: 'Invalid lat',
            latitude: 95.0,
            longitude: 77.59,
            reportedAt: now,
            status: WasteReportStatus.submitted,
          ),
          WasteReport(
            id: 'RPT-5',
            incidentId: 'INC-RESOLVED',
            category: WasteCategory.other,
            description: 'Resolved in viewport',
            latitude: 12.9720,
            longitude: 77.5950,
            reportedAt: now.subtract(const Duration(hours: 2)),
            status: WasteReportStatus.resolved,
          ),
        ],
      );

      final localIncidentService = LocalMapIncidentService(reportService: service);
      const viewportBounds = MapBoundingBox(
        minLat: 12.95,
        minLon: 77.57,
        maxLat: 12.99,
        maxLon: 77.62,
      );

      final allInView = await localIncidentService.fetchViewportIncidents(
        bounds: viewportBounds,
      );
      expect(allInView.incidents.length, 2);
      final grouped = allInView.incidents.firstWhere((e) => e.id == 'INC-SAME');
      expect(grouped.reportCount, 2);
      expect(grouped.linkedReport?.reporterId, isNull);

      final activeOnly = await localIncidentService.fetchViewportIncidents(
        bounds: viewportBounds,
        statusFilter: const MapStatusFilter.activeOnly(),
      );
      expect(activeOnly.incidents.length, 1);
      expect(activeOnly.incidents.first.id, 'INC-SAME');
    });

    test('supports pagination limit and offset deterministically', () async {
      final now = DateTime(2026, 12, 28, 9, 0);
      final reports = [
        for (var i = 1; i <= 5; i++)
          WasteReport(
            id: 'RPT-$i',
            incidentId: 'INC-$i',
            category: WasteCategory.plastic,
            description: 'Incident $i',
            latitude: 12.971 + (i * 0.0005),
            longitude: 77.594 + (i * 0.0005),
            reportedAt: now.add(Duration(minutes: i)),
            status: WasteReportStatus.submitted,
          ),
      ];

      final service = LocalMapIncidentService(
        reportService: SampleWasteReportService(seedReports: reports),
      );
      const bounds = MapBoundingBox(
        minLat: 12.95,
        minLon: 77.57,
        maxLat: 12.99,
        maxLon: 77.62,
      );

      final page1 = await service.fetchViewportIncidents(
        bounds: bounds,
        limit: 2,
        offset: 0,
      );
      expect(page1.incidents.length, 2);
      expect(page1.hasMore, isTrue);

      final page2 = await service.fetchViewportIncidents(
        bounds: bounds,
        limit: 2,
        offset: 2,
      );
      expect(page2.incidents.length, 2);
      expect(page2.hasMore, isTrue);

      final page3 = await service.fetchViewportIncidents(
        bounds: bounds,
        limit: 2,
        offset: 4,
      );
      expect(page3.incidents.length, 1);
      expect(page3.hasMore, isFalse);
    });
  });

  group('MapScreen Task 7B.1 Viewport & Status Integration', () {
    testWidgets('supports status filters (Active Only & Resolved) without duplicate labels',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: const _FixedLocationService(),
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Status: All'), findsOneWidget);
      expect(find.byType(WasteMapMarker), findsNWidgets(5));

      await tester.tap(find.text('Status: All'));
      await tester.pumpAndSettle();

      expect(find.byType(MapStatusFilterSheet), findsOneWidget);
      await tester.tap(find.text('Active Only'));
      await tester.pumpAndSettle();

      expect(find.text('Status: Active Only'), findsOneWidget);
      expect(find.text('4 reports • OpenStreetMap'), findsOneWidget);
      expect(find.byType(WasteMapMarker), findsNWidgets(4));

      await tester.tap(find.text('Status: Active Only'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Resolved'));
      await tester.pumpAndSettle();

      expect(find.text('Status: Resolved'), findsOneWidget);
      expect(find.text('1 reports • OpenStreetMap'), findsOneWidget);
      expect(find.byType(WasteMapMarker), findsOneWidget);
    });

    testWidgets('supports paginated Load More inside viewport and groups canonical reports',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final service = _RecordingMapIncidentService(
        onFetch: ({
          required bounds,
          category,
          statusFilter = const MapStatusFilter.all(),
          limit = 200,
          offset = 0,
        }) async {
          if (offset == 0) {
            return MapViewportResult(
              incidents: [
                WasteIncidentMarkerItem(
                  id: 'INC-PAG-1',
                  category: WasteCategory.plastic,
                  status: WasteReportStatus.submitted,
                  latitude: 12.9718,
                  longitude: 77.5948,
                  reportCount: 3,
                  addressText: 'Grouped Corner Bin',
                  reportedAt: DateTime(2026, 12, 28, 10, 0),
                ),
              ],
              hasMore: true,
              isSupabaseBacked: true,
            );
          }
          return MapViewportResult(
            incidents: [
              WasteIncidentMarkerItem(
                id: 'INC-PAG-2',
                category: WasteCategory.eWaste,
                status: WasteReportStatus.underReview,
                latitude: 12.9725,
                longitude: 77.5958,
                reportCount: 1,
                addressText: 'Metro Junction',
                reportedAt: DateTime(2026, 12, 28, 9, 30),
              ),
            ],
            hasMore: false,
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
              mapIncidentService: service,
              tileProvider: _TestTileProvider(),
              viewportPageLimit: 1,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(WasteMapMarker), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // Grouped reportCount badge
      expect(find.text('Showing 1 in view'), findsOneWidget);
      expect(find.text('Load More'), findsOneWidget);

      await tester.tap(find.text('Load More'));
      await tester.pumpAndSettle();

      expect(find.byType(WasteMapMarker), findsNWidgets(2));
      expect(find.text('2 reports • OpenStreetMap'), findsOneWidget);
      expect(find.text('Load More'), findsNothing);

      // Tapping grouped marker displays sanitized canonical incident details.
      await tester.tap(find.byType(WasteMapMarker).first);
      await tester.pumpAndSettle();
      expect(find.byType(WasteReportDetailsCard), findsOneWidget);
      expect(find.text('Grouped Corner Bin'), findsOneWidget);
    });

    testWidgets('ignores stale responses when newer filter request finishes first and recovers from network failure',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final staleInitialCompleter = Completer<MapViewportResult>();
      var callCount = 0;

      final service = _RecordingMapIncidentService(
        onFetch: ({
          required bounds,
          category,
          statusFilter = const MapStatusFilter.all(),
          limit = 200,
          offset = 0,
        }) {
          callCount++;
          if (callCount == 1) {
            return staleInitialCompleter.future;
          }
          if (callCount == 2) {
            return SynchronousFuture(
              MapViewportResult(
                incidents: [
                  WasteIncidentMarkerItem(
                    id: 'INC-FRESH',
                    category: WasteCategory.organic,
                    status: WasteReportStatus.inProgress,
                    latitude: 12.9716,
                    longitude: 77.5946,
                    reportCount: 1,
                    addressText: 'Fresh Filtered Site',
                    reportedAt: DateTime(2026, 12, 28, 12, 0),
                  ),
                ],
                hasMore: false,
                isSupabaseBacked: true,
              ),
            );
          }
          if (callCount == 3) {
            return Future<MapViewportResult>.error(
              Exception('Timeout fetching viewport'),
            );
          }
          return SynchronousFuture(
            const MapViewportResult(
              incidents: [],
              hasMore: false,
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
              mapIncidentService: service,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Loading waste reports...'), findsOneWidget);

      // Apply category filter while initial viewport request is still in-flight.
      await tester.ensureVisible(find.text('Organic'));
      await tester.tap(find.text('Organic'));
      await tester.pumpAndSettle();
      expect(find.text('1 reports • OpenStreetMap'), findsOneWidget);

      // Complete stale request 1 with 5 dummy items -> must be ignored.
      staleInitialCompleter.complete(
        MapViewportResult(
          incidents: [
            for (var i = 0; i < 4; i++)
              WasteIncidentMarkerItem(
                id: 'STALE-$i',
                category: WasteCategory.plastic,
                status: WasteReportStatus.submitted,
                latitude: 12.971 + (i * 0.001),
                longitude: 77.594,
                reportCount: 1,
              ),
          ],
          hasMore: false,
          isSupabaseBacked: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 reports • OpenStreetMap'), findsOneWidget);
      expect(find.byType(WasteMapMarker), findsOneWidget);

      // Trigger network failure (call 3), verify error banner, then retry to empty state (call 4).
      await tester.ensureVisible(find.text('All'));
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not load waste reports. Tap retry.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('No waste reports found for this view.'), findsOneWidget);
    });

    testWidgets('debounces rapid zoom-out gestures into one viewport fetch',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final service = _RecordingMapIncidentService(
        onFetch: ({
          required bounds,
          category,
          statusFilter = const MapStatusFilter.all(),
          limit = 200,
          offset = 0,
        }) async =>
            const MapViewportResult(
          incidents: [],
          hasMore: false,
          isSupabaseBacked: true,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: const _FixedLocationService(),
              mapIncidentService: service,
              tileProvider: _TestTileProvider(),
              viewportDebounceDuration: const Duration(milliseconds: 250),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialCalls = service.recordedCalls.length;

      // Rapid zoom-out twice before debounce elapses.
      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pump(const Duration(milliseconds: 60));

      // Before debounce period finishes, no extra call should have fired yet.
      expect(service.recordedCalls.length, initialCalls);

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(service.recordedCalls.length, initialCalls + 1);
    });
  });
}
