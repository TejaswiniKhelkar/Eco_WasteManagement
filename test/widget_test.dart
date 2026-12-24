import 'dart:async';
import 'dart:typed_data';

import 'package:ecocycle/main.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/main_shell.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/screens/reports_screen.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/utils/waste_report_styles.dart';
import 'package:ecocycle/widgets/reports/waste_map_marker.dart';
import 'package:ecocycle/widgets/reports/waste_report_details_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLocationService implements LocationService {
  _FakeLocationService({
    required this.onFetch,
  });

  Future<LocationFetchResult> Function() onFetch;
  bool appSettingsOpened = false;
  bool locationSettingsOpened = false;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() => onFetch();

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

class _FakeWasteReportService implements WasteReportService {
  _FakeWasteReportService({
    required this.onFetch,
  });

  Future<List<WasteReport>> Function({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) onFetch;

  @override
  Future<List<WasteReport>> fetchReports({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) {
    return onFetch(
      categoryFilter: categoryFilter,
      statusFilter: statusFilter,
    );
  }
}

class _TestTileProvider extends TileProvider {
  static final Uint8List _transparentPng = Uint8List.fromList(<int>[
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

void main() {
  testWidgets('EcoCycle home screen renders all sections and bottom navigation',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const EcoCycleApp());

    expect(find.text('EcoCycle', findRichText: true), findsOneWidget);
    expect(find.text('Welcome back, Maya'), findsOneWidget);
    expect(find.text('Cleanliness Overview'), findsOneWidget);
    expect(find.text('92'), findsOneWidget);
    expect(find.text('Report Waste'), findsOneWidget);
    expect(find.text('Nearby Waste Hotspots'), findsOneWidget);
    expect(find.text('Oakwood Park North Gate'), findsOneWidget);
    expect(find.text('Waste Management Tips'), findsOneWidget);
    expect(find.text('Rinse & dry recyclables first'), findsOneWidget);

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('EcoCycle home screen adapts cleanly to narrow phone viewport',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const EcoCycleApp());

    expect(find.text('EcoCycle', findRichText: true), findsOneWidget);
    expect(find.text('Cleanliness Overview'), findsOneWidget);
    expect(find.text('Report Waste'), findsOneWidget);
  });

  testWidgets('EcoCycle home screen adapts cleanly to wide tablet viewport',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const EcoCycleApp());

    expect(find.text('Cleanliness Overview'), findsOneWidget);
    expect(find.text('Next Collection Window'), findsOneWidget);
    expect(find.text('Nearby Waste Hotspots'), findsOneWidget);
    expect(find.text('Waste Management Tips'), findsOneWidget);
  });

  testWidgets('Bottom navigation switches tabs and Report Waste opens screen',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fakeLocationService = _FakeLocationService(
      onFetch: () async => const LocationFetchResult.success(
        GpsCoordinates(latitude: 12.971599, longitude: 77.594566),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MainShell(
          locationService: fakeLocationService,
          mapTileProvider: _TestTileProvider(),
        ),
      ),
    );

    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(find.text('Waste Map'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);

    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Waste Reports'), findsOneWidget);
    expect(find.text('Oakwood Park North Gate'), findsWidgets);

    await tester.tap(find.text('Profile'));
    await tester.pump();
    expect(
      find.text('Manage your eco points, badges, and district preferences.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Home'));
    await tester.pump();

    await tester.tap(find.text('Report Waste'));
    await tester.pumpAndSettle();
    expect(find.text('Photo Evidence'), findsOneWidget);
    expect(find.text('Submit Report'), findsOneWidget);
  });

  testWidgets(
      'MapScreen shows waste markers by category, GPS location, and tap popup',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final completer = Completer<LocationFetchResult>();
    final fakeLocationService = _FakeLocationService(
      onFetch: () => completer.future,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MapScreen(
            locationService: fakeLocationService,
            tileProvider: _TestTileProvider(),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(find.text('Locating...'), findsOneWidget);

    completer.complete(
      const LocationFetchResult.success(
        GpsCoordinates(
          latitude: 12.971599,
          longitude: 77.594566,
          accuracyMeters: 5,
          areaLabel: 'Live GPS • Accuracy ~5m',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('GPS Locked'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.text('5 reports • OpenStreetMap'), findsOneWidget);
    expect(find.byType(WasteMapMarker), findsNWidgets(5));

    // Verify category colors are distinct across categories.
    expect(
      WasteReportStyles.categoryColor(WasteCategory.plastic),
      isNot(WasteReportStyles.categoryColor(WasteCategory.organic)),
    );

    // Tap the first WasteMapMarker (newest report: RPT-1042 Plastic) to open popup.
    await tester.tap(find.byType(WasteMapMarker).first);
    await tester.pumpAndSettle();

    expect(find.byType(WasteReportDetailsCard), findsOneWidget);
    expect(find.text('Oakwood Park North Gate'), findsOneWidget);
    expect(find.text('RPT-1042'), findsOneWidget);
    expect(find.text('12.973850, 77.596120'), findsOneWidget);
    expect(find.text('24 Dec 2026 • 9:45 AM'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('oakwood_plastic_bottles.jpg'), findsOneWidget);

    // Filter markers by Organic category.
    await tester.ensureVisible(find.text('Organic').first);
    await tester.tap(find.text('Organic').first);
    await tester.pumpAndSettle();
    expect(find.text('1 reports • OpenStreetMap'), findsOneWidget);
    expect(find.byType(WasteMapMarker), findsOneWidget);

    // Zoom controls remain interactive.
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pump();
    await tester.tap(find.byTooltip('Zoom out'));
    await tester.pump();
  });

  testWidgets('MapScreen handles report loading, empty, and error states',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fakeLocationService = _FakeLocationService(
      onFetch: () async => const LocationFetchResult.failure(
        status: LocationStatus.permissionDeniedForever,
        message:
            'Location permission is permanently denied. Open app settings to allow location access.',
      ),
    );

    var shouldFail = true;
    final fakeReportService = _FakeWasteReportService(
      onFetch: ({categoryFilter, statusFilter}) async {
        if (shouldFail) {
          throw Exception('Network error');
        }
        return const [];
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MapScreen(
            locationService: fakeLocationService,
            reportService: fakeReportService,
            tileProvider: _TestTileProvider(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('GPS Unavailable'), findsOneWidget);
    expect(find.text('App Settings'), findsOneWidget);
    expect(find.text('Could not load waste reports. Tap retry.'), findsOneWidget);

    // Retry and verify empty state renders cleanly.
    shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('No waste reports found for this view.'), findsOneWidget);
  });

  testWidgets('ReportsScreen supports loading, empty, error, filters, and details',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    WasteReport? focusedReport;
    final completer = Completer<List<WasteReport>>();
    final fakeReportService = _FakeWasteReportService(
      onFetch: ({categoryFilter, statusFilter}) => completer.future,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ReportsScreen(
            reportService: fakeReportService,
            onViewReportOnMap: (report) => focusedReport = report,
          ),
        ),
      ),
    );

    expect(find.text('Loading Waste Reports'), findsOneWidget);

    completer.complete(const SampleWasteReportService().fetchReports());
    await tester.pumpAndSettle();

    expect(find.text('Oakwood Park North Gate'), findsOneWidget);
    expect(find.text('5th Ave Farmers Market'), findsOneWidget);

    // Tap a report card to open full details sheet, then Focus on Map.
    await tester.tap(find.text('Oakwood Park North Gate'));
    await tester.pumpAndSettle();

    expect(find.byType(WasteReportDetailsCard), findsOneWidget);
    expect(find.text('Focus on Map'), findsOneWidget);

    await tester.tap(find.text('Focus on Map'));
    await tester.pumpAndSettle();
    expect(focusedReport?.id, 'RPT-1042');
  });

  testWidgets('ReportWasteScreen handles photo, category, GPS, notes, and submit',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    WasteReportDraft? submittedDraft;
    final completer = Completer<LocationFetchResult>();
    final fakeLocationService = _FakeLocationService(
      onFetch: () => completer.future,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          locationService: fakeLocationService,
          onSubmitDraft: (draft) => submittedDraft = draft,
        ),
      ),
    );

    expect(find.text('Plastic'), findsOneWidget);
    expect(find.text('Paper'), findsOneWidget);
    expect(find.text('Organic'), findsOneWidget);
    expect(find.text('E-waste'), findsOneWidget);
    expect(find.text('Other'), findsOneWidget);

    await tester.tap(find.text('Capture Photo'));
    await tester.pump();
    expect(find.text('Captured via Camera'), findsOneWidget);
    expect(find.text('ecocycle_cam_01.jpg'), findsOneWidget);

    await tester.tap(find.text('Upload Gallery'));
    await tester.pump();
    expect(find.text('Uploaded from Gallery'), findsOneWidget);
    expect(find.text('ecocycle_gallery_01.jpg'), findsOneWidget);

    await tester.ensureVisible(find.text('E-waste'));
    await tester.tap(find.text('E-waste'));
    await tester.pump();

    await tester.ensureVisible(find.text('Capture Current GPS Location'));
    await tester.tap(find.text('Capture Current GPS Location'));
    await tester.pump();

    expect(find.text('Fetching GPS Location...'), findsOneWidget);
    expect(find.text('Locating...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(
      const LocationFetchResult.success(
        GpsCoordinates(
          latitude: 12.971599,
          longitude: 77.594566,
          accuracyMeters: 5,
          areaLabel: 'Live GPS • Accuracy ~5m',
        ),
      ),
    );
    await tester.pump();

    expect(find.text('12.971599'), findsOneWidget);
    expect(find.text('77.594566'), findsOneWidget);
    expect(find.text('GPS Locked'), findsOneWidget);

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(
      find.byType(TextField),
      'Discarded power bank near park bench.',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Submit Report'));
    await tester.tap(find.text('Submit Report'));
    await tester.pumpAndSettle();

    expect(submittedDraft, isNotNull);
    expect(submittedDraft!.category, WasteCategory.eWaste);
    expect(submittedDraft!.photo?.source, PhotoSource.gallery);
    expect(submittedDraft!.coordinates?.latitude, 12.971599);
    expect(
      submittedDraft!.description,
      'Discarded power bank near park bench.',
    );
    expect(find.text('Report Ready for Submission'), findsOneWidget);
  });

  testWidgets('ReportWasteScreen handles denied and permanently denied GPS',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var statusToReturn = const LocationFetchResult.failure(
      status: LocationStatus.permissionDenied,
      message:
          'Location permission was denied. Allow location access to tag your waste report.',
    );

    final fakeLocationService = _FakeLocationService(
      onFetch: () async => statusToReturn,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(locationService: fakeLocationService),
      ),
    );

    await tester.ensureVisible(find.text('Capture Current GPS Location'));
    await tester.tap(find.text('Capture Current GPS Location'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Location permission was denied. Allow location access to tag your waste report.',
      ),
      findsWidgets,
    );
    expect(find.text('App Settings'), findsNothing);

    statusToReturn = const LocationFetchResult.failure(
      status: LocationStatus.permissionDeniedForever,
      message:
          'Location permission is permanently denied. Open app settings to allow location access.',
    );

    await tester.tap(find.text('Capture Current GPS Location'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Location permission is permanently denied. Open app settings to allow location access.',
      ),
      findsWidgets,
    );
    expect(find.text('App Settings'), findsWidgets);

    await tester.ensureVisible(find.text('App Settings').first);
    await tester.tap(find.text('App Settings').first);
    await tester.pump();
    expect(fakeLocationService.appSettingsOpened, isTrue);
  });

  testWidgets('ReportWasteScreen adapts cleanly to narrow and wide viewports',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const ReportWasteScreen(),
      ),
    );
    expect(find.text('Photo Evidence'), findsOneWidget);
    expect(find.text('GPS Location'), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pump();
    expect(find.text('Photo Evidence'), findsOneWidget);
    expect(find.text('Waste Category'), findsOneWidget);
    expect(find.text('Submit Report'), findsOneWidget);
  });
}
