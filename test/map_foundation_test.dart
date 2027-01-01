import 'dart:async';

import 'package:ecocycle/config/supabase_config.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/models/waste_report_query.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/services/browser_geolocation_mapper.dart';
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

class _FakeLiveLocationService implements LiveLocationService {
  _FakeLiveLocationService({
    required this.onFetch,
    this.canOpenPlatformSettings = false,
  }) {
    _streamController = StreamController<LocationFetchResult>.broadcast(
      onListen: () {
        listenCount++;
        streamCanceled = false;
      },
      onCancel: () {
        streamCanceled = true;
      },
    );
  }

  final Future<LocationFetchResult> Function() onFetch;
  @override
  final bool canOpenPlatformSettings;

  late final StreamController<LocationFetchResult> _streamController;
  bool streamCanceled = false;
  int listenCount = 0;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() => onFetch();

  @override
  Stream<LocationFetchResult> watchLocation() => _streamController.stream;

  void emitUpdate(LocationFetchResult result) {
    _streamController.add(result);
  }

  Future<void> close() => _streamController.close();

  @override
  Future<bool> openAppSettings() async => canOpenPlatformSettings;

  @override
  Future<bool> openLocationSettings() async => canOpenPlatformSettings;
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

    testWidgets(
        'Task 9A: OSM TileLayer uses policy defaults, keeps attribution visible when popup opens, and supports zoom + retry',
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
              initialZoom: 14.0,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify OSM TileLayer configuration & policy settings.
      final tileLayer = tester.widget<TileLayer>(find.byType(TileLayer));
      expect(
        tileLayer.urlTemplate,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      );
      expect(tileLayer.subdomains, isEmpty);
      expect(tileLayer.maxNativeZoom, 19);
      expect(SupabaseConfig.resolvedOsmUserAgent, 'com.ecocycle.waste_management');
      expect(
        tileLayer.evictErrorTileStrategy,
        EvictErrorTileStrategy.notVisibleRespectMargin,
      );

      // Verify interactive zoom in / zoom out buttons update map camera zoom.
      final mapWidget = tester.widget<FlutterMap>(find.byType(FlutterMap));
      final controller = mapWidget.mapController!;
      expect(controller.camera.zoom, 15.5);

      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
      expect(controller.camera.zoom, 16.5);

      await tester.tap(find.byTooltip('Zoom out'));
      await tester.pumpAndSettle();
      expect(controller.camera.zoom, 15.5);

      // Attribution stays visible even after tapping a marker hides _LocationDetailsCard.
      await tester.tap(find.byType(WasteMapMarker).first);
      await tester.pumpAndSettle();
      expect(find.byType(WasteReportDetailsCard), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

      // Tapping attribution opens OSM copyright & tile policy dialog.
      await tester.tap(find.byKey(const ValueKey('map_attribution_chip')));
      await tester.pumpAndSettle();
      expect(find.text('Map Data & Attribution'), findsOneWidget);
      expect(find.textContaining('ODbL'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    testWidgets('Task 9A: Rejects malformed OSM tile URL template safely',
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
              osmTileUrlTemplate: 'ftp://invalid-tiles.example.org/tiles.png',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TileLayer), findsNothing);
      expect(
        find.text('Invalid OpenStreetMap tile URL template configuration.'),
        findsOneWidget,
      );
    });
  });

  group('Task 9B: Browser Geolocation & Live Location Stream', () {
    test(
        'BrowserGeolocationMapper maps W3C error codes, insecure origins, and coordinates without fake fallbacks',
        () {
      final insecure = BrowserGeolocationMapper.insecureContextFailure();
      expect(insecure.isSuccess, isFalse);
      expect(insecure.status, LocationStatus.serviceDisabled);
      expect(insecure.message, contains('HTTPS'));

      final dismissed = BrowserGeolocationMapper.mapPositionError(
        errorCode: BrowserGeolocationMapper.codePermissionDenied,
        permissionState: 'prompt',
      );
      expect(dismissed.status, LocationStatus.permissionDenied);
      expect(dismissed.coordinates, isNull);

      final blocked = BrowserGeolocationMapper.mapPositionError(
        errorCode: BrowserGeolocationMapper.codePermissionDenied,
        permissionState: 'denied',
      );
      expect(blocked.status, LocationStatus.permissionDeniedForever);
      expect(blocked.message, contains('Chrome'));

      final unavailable = BrowserGeolocationMapper.mapPositionError(
        errorCode: BrowserGeolocationMapper.codePositionUnavailable,
      );
      expect(unavailable.status, LocationStatus.serviceDisabled);

      final timedOut = BrowserGeolocationMapper.mapPositionError(
        errorCode: BrowserGeolocationMapper.codeTimeout,
      );
      expect(timedOut.status, LocationStatus.error);
      expect(timedOut.message, contains('timed out'));

      final invalid = BrowserGeolocationMapper.mapCoordinates(
        latitude: double.nan,
        longitude: 77.59,
        isLiveStream: false,
      );
      expect(invalid.isSuccess, isFalse);

      final oneShot = BrowserGeolocationMapper.mapCoordinates(
        latitude: 12.9716,
        longitude: 77.5946,
        accuracyMeters: 18.4,
        isLiveStream: false,
      );
      expect(oneShot.isSuccess, isTrue);
      expect(oneShot.coordinates?.accuracyMeters, 18);
      expect(oneShot.coordinates?.areaLabel, 'Browser GPS • Accuracy ~18m');

      final live = BrowserGeolocationMapper.mapCoordinates(
        latitude: 12.9720,
        longitude: 77.5950,
        accuracyMeters: 9.2,
        isLiveStream: true,
      );
      expect(live.coordinates?.areaLabel, 'Live Location • Accuracy ~9m');
    });

    testWidgets(
        'MapScreen streams live browser position updates, shows LIVE only when streaming, hides native settings on web, and cancels stream on dispose',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final liveService = _FakeLiveLocationService(
        canOpenPlatformSettings: false,
        onFetch: () async => const LocationFetchResult.success(
          GpsCoordinates(
            latitude: 12.9716,
            longitude: 77.5946,
            accuracyMeters: 22,
            areaLabel: 'Browser GPS • Accuracy ~22m',
          ),
        ),
      );
      addTearDown(() {
        liveService.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              locationService: liveService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // One-time fix succeeded: coordinates & accuracy shown, NOT yet claiming LIVE stream.
      expect(find.text('12.971600'), findsOneWidget);
      expect(find.text('77.594600'), findsOneWidget);
      expect(find.text('±22m'), findsOneWidget);
      expect(find.byKey(const ValueKey('map_live_tracking_badge')), findsNothing);
      expect(liveService.listenCount, 1);

      // Browser stream emits new coordinates -> marker/coords update & LIVE pill turns on.
      liveService.emitUpdate(
        const LocationFetchResult.success(
          GpsCoordinates(
            latitude: 12.9728,
            longitude: 77.5960,
            accuracyMeters: 9,
            areaLabel: 'Live Location • Accuracy ~9m',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('12.972800'), findsOneWidget);
      expect(find.text('77.596000'), findsOneWidget);
      expect(find.text('±9m'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('map_live_tracking_badge')),
        findsOneWidget,
      );

      // Stream emits browser permission revocation -> clears coordinates and shows Retry (not App Settings).
      liveService.emitUpdate(
        BrowserGeolocationMapper.blockedInBrowserFailure(),
      );
      await tester.pumpAndSettle();

      expect(find.text('--.------'), findsNWidgets(2));
      expect(find.text('You'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('App Settings'), findsNothing);
      expect(liveService.streamCanceled, isTrue);
    });

    testWidgets(
        'MapScreen pauses active location stream when tab becomes inactive and disposes subscription cleanly',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final liveService = _FakeLiveLocationService(
        onFetch: () async => const LocationFetchResult.success(
          GpsCoordinates(latitude: 12.9716, longitude: 77.5946),
        ),
      );
      addTearDown(() {
        liveService.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              isActive: true,
              locationService: liveService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(liveService.streamCanceled, isFalse);

      // Switching away from Map tab pauses browser location watch.
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: MapScreen(
              isActive: false,
              locationService: liveService,
              tileProvider: _TestTileProvider(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(liveService.streamCanceled, isTrue);

      // Unmounting widget leaves subscription cleanly disposed.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(liveService.streamCanceled, isTrue);
    });
  });
}
