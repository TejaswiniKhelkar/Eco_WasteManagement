import 'package:ecocycle/data/sample_waste_reports.dart';
import 'package:ecocycle/models/map_cluster_models.dart';
import 'package:ecocycle/models/map_heatmap_models.dart';
import 'package:ecocycle/models/map_viewport_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/screens/waste_report_details_screen.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/map_heatmap_service.dart';
import 'package:ecocycle/services/map_incident_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/widgets/map/cluster_incident_list_sheet.dart';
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
  const _FixedLocationService({this.fail = true});

  final bool fail;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async {
    if (fail) {
      return const LocationFetchResult.failure(
        status: LocationStatus.permissionDenied,
        message: 'Location disabled for deterministic cluster test zoom.',
      );
    }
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

class _FakeClusterIncidentService implements MapIncidentService {
  _FakeClusterIncidentService(this._items);

  List<WasteIncidentMarkerItem> _items;
  int fetchCount = 0;

  @override
  Future<MapViewportResult> fetchViewportIncidents({
    required MapBoundingBox bounds,
    WasteCategory? category,
    MapStatusFilter statusFilter = const MapStatusFilter.all(),
    int limit = 200,
    int offset = 0,
  }) async {
    fetchCount++;
    final filtered = _items.where((item) {
      if (category != null && item.category != category) return false;
      if (!statusFilter.matches(item.status)) return false;
      return true;
    }).toList(growable: false);

    return MapViewportResult(
      incidents: filtered,
      hasMore: false,
      isSupabaseBacked: true,
    );
  }

  void replaceItems(List<WasteIncidentMarkerItem> next) {
    _items = next;
  }
}

class _StubHeatmapService implements MapHeatmapService {
  const _StubHeatmapService(this.cells);

  final List<WasteHeatmapCell> cells;

  @override
  Future<WasteHeatmapResult> fetchHeatmapCells({
    required MapBoundingBox bounds,
    required double zoom,
    WasteCategory? category,
    int limit = 150,
  }) async {
    return WasteHeatmapResult(
      cells: cells,
      totalActiveIncidents: cells.fold<int>(
        0,
        (sum, c) => sum + c.activeIncidentCount,
      ),
      maxCellDensity: cells.isEmpty ? 0 : cells.first.densityScore,
      isSupabaseBacked: true,
    );
  }
}

WasteIncidentMarkerItem _incident(
  String id,
  double lat,
  double lon, {
  WasteCategory category = WasteCategory.plastic,
  WasteReportStatus status = WasteReportStatus.submitted,
  int reportCount = 1,
  String? address,
}) {
  return WasteIncidentMarkerItem(
    id: id,
    category: category,
    status: status,
    latitude: lat,
    longitude: lon,
    reportCount: reportCount,
    addressText: address ?? 'Site $id',
    reportedAt: DateTime(2026, 12, 28, 10, 0),
  );
}

void main() {
  group('IncidentClusteringEngine unit behavior', () {
    test('handles empty, single, and invalid coordinate inputs safely', () {
      expect(
        IncidentClusteringEngine.cluster(const [], zoom: 12.0),
        isEmpty,
      );

      final singleAndInvalid = [
        _incident('INC-1', 12.9716, 77.5946),
        _incident('INC-NAN', double.nan, 77.5946),
        _incident('INC-OOB', 120.0, 77.5946),
      ];
      final result = IncidentClusteringEngine.cluster(
        singleAndInvalid,
        zoom: 12.0,
      );
      expect(result.length, 1);
      expect(result.first.isCluster, isFalse);
      expect(result.first.incidentCount, 1);
    });

    test('clusters nearby incidents, isolates distant incidents, and expands on zoom',
        () {
      final items = [
        // Two nearby spots (~350m apart)
        _incident('INC-NEAR-1', 12.9716, 77.5946, reportCount: 5),
        _incident('INC-NEAR-2', 12.9740, 77.5965, reportCount: 3),
        // Distant spot (~15 km away)
        _incident('INC-FAR', 13.1050, 77.6800, reportCount: 2),
      ];

      // Zoomed out -> nearby cluster together while distant remains separate.
      final zoomedOut = IncidentClusteringEngine.cluster(items, zoom: 12.0);
      expect(zoomedOut.length, 2);
      final cluster = zoomedOut.firstWhere((c) => c.isCluster);
      // Must count canonical incidents (2), NOT reportCount sum (8)!
      expect(cluster.incidentCount, 2);
      expect(cluster.totalReportCount, 8);
      expect(zoomedOut.any((c) => !c.isCluster && c.singleIncident.id == 'INC-FAR'), isTrue);

      // Zoomed in -> nearby incidents separate completely.
      final zoomedIn = IncidentClusteringEngine.cluster(items, zoom: 15.5);
      expect(zoomedIn.length, 3);
      expect(zoomedIn.every((c) => !c.isCluster), isTrue);
    });

    test('deduplicates duplicate canonical IDs and respects enabled=false', () {
      final duplicated = [
        _incident('INC-DUP', 12.9716, 77.5946, reportCount: 2),
        _incident('INC-DUP', 12.9716, 77.5946, reportCount: 4),
        _incident('INC-OTHER', 12.9720, 77.5950, reportCount: 1),
      ];

      final clustered = IncidentClusteringEngine.cluster(
        duplicated,
        zoom: 12.0,
      );
      expect(clustered.length, 1);
      expect(clustered.first.incidentCount, 2);
      expect(clustered.first.totalReportCount, 5);

      final unclustered = IncidentClusteringEngine.cluster(
        duplicated,
        zoom: 11.0,
        enabled: false,
      );
      expect(unclustered.length, 2);
      expect(unclustered.every((c) => !c.isCluster), isTrue);
    });

    test('detects coincident incidents cleanly to prevent infinite zoom loops', () {
      final coincident = IncidentClusteringEngine.cluster(
        [
          _incident('INC-C1', 12.97160, 77.59460, category: WasteCategory.plastic),
          _incident('INC-C2', 12.97162, 77.59462, category: WasteCategory.eWaste),
        ],
        zoom: 14.0,
      );
      expect(coincident.length, 1);
      expect(coincident.first.hasCoincidentCoordinates, isTrue);
      expect(
        IncidentClusteringEngine.nextExpansionZoom(
          cluster: coincident.first,
          currentZoom: 14.0,
        ),
        isNull,
      );
    });

    test('clusters 2000 incidents quickly without quadratic slowdown', () {
      final largeDataset = [
        for (var i = 0; i < 2000; i++)
          _incident(
            'INC-$i',
            12.90 + (i % 50) * 0.002,
            77.50 + (i ~/ 50) * 0.002,
          ),
      ];

      final sw = Stopwatch()..start();
      final result = IncidentClusteringEngine.cluster(
        largeDataset,
        zoom: 12.0,
      );
      sw.stop();

      expect(result, isNotEmpty);
      expect(result.length, lessThan(2000));
      expect(sw.elapsedMilliseconds, lessThan(500));
    });
  });

  group('MapScreen Task 7B.2B Clustering UI Integration', () {
    testWidgets(
        'displays cluster count at low zoom, expands progressively on tap, and allows toggle off',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final items = SampleWasteReports.items
          .take(3)
          .map(WasteIncidentMarkerItem.fromWasteReport)
          .toList(growable: false);
      final service = _FakeClusterIncidentService(items);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              initialZoom: 11.5,
              locationService: const _FixedLocationService(fail: true),
              mapIncidentService: service,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // At zoom 11.5, all 3 nearby sites group into 1 cluster displaying canonical count "3".
      expect(find.byType(IncidentClusterMarker), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.byType(WasteMapMarker), findsNothing);

      // Tapping cluster zooms in progressively until separated.
      await tester.tap(find.byType(IncidentClusterMarker));
      await tester.pumpAndSettle();
      if (find.byType(IncidentClusterMarker).evaluate().isNotEmpty) {
        await tester.tap(find.byType(IncidentClusterMarker));
        await tester.pumpAndSettle();
      }

      expect(find.byType(IncidentClusterMarker), findsNothing);
      expect(find.byType(WasteMapMarker), findsNWidgets(3));

      // Zoom out and test disabling/enabling Cluster toggle cleanly.
      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pump();
      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pump();
      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pumpAndSettle();
      expect(find.byType(IncidentClusterMarker), findsOneWidget);

      await tester.tap(find.text('Cluster'));
      await tester.pump();
      expect(find.byType(IncidentClusterMarker), findsNothing);
      expect(find.byType(WasteMapMarker), findsNWidgets(3));
    });

    testWidgets(
        'opens ClusterIncidentListSheet for coincident small clusters and opens details screen on selection',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final coincidentItems = [
        _incident(
          'INC-CO-1',
          12.97160,
          77.59460,
          category: WasteCategory.plastic,
          reportCount: 4,
          address: 'Market Corner Bin A',
        ),
        _incident(
          'INC-CO-2',
          12.97161,
          77.59461,
          category: WasteCategory.eWaste,
          reportCount: 2,
          address: 'Market Corner Drop B',
        ),
      ];
      final service = _FakeClusterIncidentService(coincidentItems);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              initialZoom: 15.0,
              locationService: const _FixedLocationService(fail: true),
              mapIncidentService: service,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cluster badge shows 2 canonical incidents (not 6 citizen reports).
      expect(find.byType(IncidentClusterMarker), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byType(IncidentClusterMarker));
      await tester.pumpAndSettle();

      expect(find.byType(ClusterIncidentListSheet), findsOneWidget);
      expect(find.text('2 Nearby Incidents'), findsOneWidget);
      expect(find.text('Market Corner Bin A'), findsOneWidget);
      expect(find.text('Market Corner Drop B'), findsOneWidget);

      await tester.tap(find.text('Market Corner Drop B'));
      await tester.pumpAndSettle();

      expect(find.byType(WasteReportDetailsScreen), findsOneWidget);
      expect(find.text('Market Corner Drop B'), findsWidgets);
    });

    testWidgets(
        'works seamlessly alongside Heatmap overlay, status filters, and viewport refreshes',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mixedItems = [
        _incident(
          'INC-M1',
          12.9716,
          77.5946,
          status: WasteReportStatus.submitted,
          reportCount: 3,
        ),
        _incident(
          'INC-M2',
          12.9722,
          77.5952,
          status: WasteReportStatus.resolved,
          reportCount: 1,
        ),
      ];
      final incidentService = _FakeClusterIncidentService(mixedItems);
      const heatmapService = _StubHeatmapService([
        WasteHeatmapCell(
          latitude: 12.9718,
          longitude: 77.5948,
          radiusMeters: 350,
          activeIncidentCount: 1,
          totalReportCount: 3,
          densityScore: 1.0,
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              initialZoom: 12.0,
              locationService: const _FixedLocationService(fail: true),
              mapIncidentService: incidentService,
              mapHeatmapService: heatmapService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cluster of 2 incidents initially.
      expect(find.byType(IncidentClusterMarker), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      // Enable Heatmap simultaneously -> Cluster remains 2, Heatmap CircleLayer renders.
      await tester.tap(find.text('Heatmap'));
      await tester.pumpAndSettle();
      expect(find.byType(IncidentClusterMarker), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.byType(CircleLayer), findsOneWidget);

      // Filter Active Only -> Resolved item removed -> 1 active WasteMapMarker remains.
      await tester.tap(find.text('Status: All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Active Only'));
      await tester.pumpAndSettle();

      expect(find.byType(IncidentClusterMarker), findsNothing);
      expect(find.byType(WasteMapMarker), findsOneWidget);

      // Simulate new data and trigger Refresh -> recalculates clusters cleanly.
      incidentService.replaceItems([
        mixedItems[0],
        _incident('INC-M3', 12.9720, 77.5950, status: WasteReportStatus.inProgress),
      ]);
      await tester.tap(find.byTooltip('Refresh GPS location'));
      await tester.pumpAndSettle();

      expect(find.byType(IncidentClusterMarker), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });
  });
}
