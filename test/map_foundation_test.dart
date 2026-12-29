import 'dart:async';

import 'package:ecocycle/config/supabase_config.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/models/waste_report_query.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/widgets/map/map_legend_sheet.dart';
import 'package:ecocycle/widgets/map/satellite_unavailable_banner.dart';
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

class _FailingImageProvider extends ImageProvider<_FailingImageProvider> {
  const _FailingImageProvider();

  @override
  Future<_FailingImageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<_FailingImageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    _FailingImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(
      Future<ImageInfo>.error(Exception('Simulated offline tile error')),
    );
  }
}

class _FailingTileProvider extends TileProvider {
  _FailingTileProvider();

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return const _FailingImageProvider();
  }
}

class _FakeLocationService implements LocationService {
  _FakeLocationService(this.onFetch);

  Future<LocationFetchResult> Function() onFetch;
  int fetchCalls = 0;
  bool appSettingsOpened = false;
  bool locationSettingsOpened = false;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() {
    fetchCalls++;
    return onFetch();
  }

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened = true;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettingsOpened = true;
    return true;
  }
}

class _StubReportService implements WasteReportService {
  _StubReportService(this.onFetch);

  final Future<List<WasteReport>> Function({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) onFetch;

  final ValueNotifier<int> _changes = ValueNotifier<int>(0);

  @override
  ValueListenable<int> get changes => _changes;

  @override
  Future<List<WasteReport>> fetchReports({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) =>
      onFetch(categoryFilter: categoryFilter, statusFilter: statusFilter);

  @override
  Future<List<WasteReport>> queryReports(
    WasteReportQuery query, {
    DateTime? referenceDate,
  }) async =>
      const [];

  @override
  Future<WasteReport?> fetchReportById(String id) async => null;

  @override
  Future<WasteReport> submitReport(WasteReportDraft draft) =>
      throw UnimplementedError();

  @override
  Future<WasteReport> updateReportStatus({
    required String reportId,
    required WasteReportStatus status,
  }) =>
      throw UnimplementedError();
}

void main() {
  group('Map layer configuration', () {
    test('validates satellite tile URL templates without hardcoded defaults',
        () {
      expect(SupabaseConfig.hasSatelliteImagery, isFalse);
      expect(SupabaseConfig.isValidTileTemplate(''), isFalse);
      expect(
        SupabaseConfig.isValidTileTemplate('ftp://tiles.example.org/{z}/{x}/{y}.png'),
        isFalse,
      );
      expect(
        SupabaseConfig.isValidTileTemplate('https://tiles.example.org/missing-xyz.png'),
        isFalse,
      );
      expect(
        SupabaseConfig.isValidTileTemplate(
          'https://tiles.example.org/sat/{z}/{x}/{y}.png',
        ),
        isTrue,
      );
    });
  });

  group('MapScreen Task 7A Foundation', () {
    testWidgets('Standard map renders with attribution and Legend sheet opens',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final locationService = _FakeLocationService(
        () async => const LocationFetchResult.success(
          GpsCoordinates(
            latitude: 12.9716,
            longitude: 77.5946,
            accuracyMeters: 14,
            areaLabel: 'Live GPS • Accuracy ~14m',
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: locationService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TileLayer), findsOneWidget);
      expect(find.text('5 reports • OpenStreetMap'), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(find.text('±14m'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);

      await tester.tap(find.text('Legend'));
      await tester.pumpAndSettle();

      expect(find.byType(MapLegendSheet), findsOneWidget);
      expect(find.text('Waste Categories'), findsOneWidget);
      expect(find.text('Report Status Dot'), findsOneWidget);
    });

    testWidgets(
        'Satellite mode without configuration shows unavailable notice and never falls back silently to OSM tiles',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final locationService = _FakeLocationService(
        () async => const LocationFetchResult.success(
          GpsCoordinates(latitude: 12.9716, longitude: 77.5946),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: locationService,
              tileProvider: _TestTileProvider(),
              satelliteTileUrlTemplate: '',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TileLayer), findsOneWidget);

      await tester.tap(find.text('Satellite'));
      await tester.pump();

      expect(find.byType(SatelliteUnavailableBanner), findsOneWidget);
      expect(find.byType(TileLayer), findsNothing);
      expect(find.text('Satellite unavailable'), findsOneWidget);

      await tester.tap(find.text('Standard').last);
      await tester.pump();

      expect(find.byType(SatelliteUnavailableBanner), findsNothing);
      expect(find.byType(TileLayer), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    });

    testWidgets(
        'Configured satellite mode renders satellite TileLayer and provider attribution',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final locationService = _FakeLocationService(
        () async => const LocationFetchResult.success(
          GpsCoordinates(latitude: 12.9716, longitude: 77.5946),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: locationService,
              tileProvider: _TestTileProvider(),
              satelliteTileUrlTemplate:
                  'https://tiles.example.org/sat/{z}/{x}/{y}.png',
              satelliteAttribution: 'Imagery © Example Provider',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Satellite'));
      await tester.pump();

      expect(find.byType(SatelliteUnavailableBanner), findsNothing);
      expect(find.byType(TileLayer), findsOneWidget);
      expect(find.text('Imagery © Example Provider'), findsOneWidget);
    });

    testWidgets('Tile errors show non-blocking banner without crashing',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final locationService = _FakeLocationService(
        () async => const LocationFetchResult.success(
          GpsCoordinates(latitude: 12.9716, longitude: 77.5946),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: locationService,
              tileProvider: _FailingTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Map tiles failed to load. Check your network connection.'),
        findsOneWidget,
      );
    });

    testWidgets(
        'Handles permission denied, permanently denied, GPS disabled, and location timeout',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var nextResult = const LocationFetchResult.failure(
        status: LocationStatus.permissionDenied,
        message: 'Location permission was denied.',
      );
      final locationService = _FakeLocationService(() async => nextResult);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: locationService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Permission denied
      expect(find.text('Location permission was denied.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // 2. GPS disabled -> opens Location Settings
      nextResult = const LocationFetchResult.failure(
        status: LocationStatus.serviceDisabled,
        message: 'Location services are turned off.',
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Location services are turned off.'), findsOneWidget);
      expect(find.text('Location Settings'), findsOneWidget);
      await tester.tap(find.text('Location Settings'));
      await tester.pump();
      expect(locationService.locationSettingsOpened, isTrue);

      // 3. Location timeout -> Retry button
      nextResult = const LocationFetchResult.failure(
        status: LocationStatus.error,
        message: 'GPS signal timed out.',
      );
      await tester.tap(find.byTooltip('Center on current location'));
      await tester.pumpAndSettle();

      expect(find.text('GPS signal timed out.'), findsOneWidget);

      // 4. Permanently denied -> App Settings
      nextResult = const LocationFetchResult.failure(
        status: LocationStatus.permissionDeniedForever,
        message: 'Location permission is permanently denied.',
      );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('App Settings'), findsOneWidget);
      await tester.tap(find.text('App Settings'));
      await tester.pump();
      expect(locationService.appSettingsOpened, isTrue);
    });

    testWidgets(
        'Recenter clears selected marker popup and avoids duplicate in-flight GPS requests',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final firstCompleter = Completer<LocationFetchResult>();
      var callNumber = 0;
      final locationService = _FakeLocationService(() {
        callNumber++;
        if (callNumber == 1) {
          return firstCompleter.future;
        }
        return SynchronousFuture(
          const LocationFetchResult.success(
            GpsCoordinates(
              latitude: 12.9716,
              longitude: 77.5946,
              accuracyMeters: 10,
            ),
          ),
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: locationService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pump();

      // In-flight request prevents duplicate fetch when tapping refresh while locating.
      expect(locationService.fetchCalls, 1);
      await tester.tap(find.byTooltip('Refresh GPS location'));
      await tester.pump();
      expect(locationService.fetchCalls, 1);

      firstCompleter.complete(
        const LocationFetchResult.success(
          GpsCoordinates(
            latitude: 12.9716,
            longitude: 77.5946,
            accuracyMeters: 10,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(WasteMapMarker).first);
      await tester.pumpAndSettle();
      expect(find.byType(WasteReportDetailsCard), findsOneWidget);

      await tester.tap(find.byTooltip('Center on current location'));
      await tester.pumpAndSettle();

      expect(find.byType(WasteReportDetailsCard), findsNothing);
      expect(locationService.fetchCalls, 2);
    });

    testWidgets(
        'Does not auto-fetch GPS when inactive tab and displays loading/error states for reports',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final locationService = _FakeLocationService(
        () async => const LocationFetchResult.success(
          GpsCoordinates(latitude: 12.9716, longitude: 77.5946),
        ),
      );
      final reportsCompleter = Completer<List<WasteReport>>();
      final reportService = _StubReportService(
        ({categoryFilter, statusFilter}) => reportsCompleter.future,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              isActive: false,
              locationService: locationService,
              reportService: reportService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(locationService.fetchCalls, 0);
      expect(find.text('Loading waste reports...'), findsOneWidget);

      reportsCompleter.completeError(Exception('Network down'));
      await tester.pumpAndSettle();

      expect(
        find.text('Could not load waste reports. Tap retry.'),
        findsOneWidget,
      );
    });
  });
}
