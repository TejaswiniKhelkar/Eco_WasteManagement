import 'dart:async';

import 'package:ecocycle/data/sample_waste_reports.dart';
import 'package:ecocycle/main.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/models/waste_report_query.dart';
import 'package:ecocycle/screens/main_shell.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/screens/reports_screen.dart';
import 'package:ecocycle/screens/waste_report_details_screen.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/utils/waste_report_filter.dart';
import 'package:ecocycle/utils/waste_report_styles.dart';
import 'package:ecocycle/widgets/reports/report_status_timeline.dart';
import 'package:ecocycle/widgets/reports/report_status_updater_card.dart';
import 'package:ecocycle/widgets/reports/waste_map_marker.dart';
import 'package:ecocycle/widgets/reports/waste_report_details_card.dart';
import 'package:flutter/foundation.dart';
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
    this.onFetchById,
    this.onUpdateStatus,
  });

  final ValueNotifier<int> _changes = ValueNotifier<int>(0);

  Future<List<WasteReport>> Function({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) onFetch;

  Future<WasteReport?> Function(String id)? onFetchById;
  Future<WasteReport> Function(String reportId, WasteReportStatus status)?
      onUpdateStatus;

  @override
  ValueListenable<int> get changes => _changes;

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

  @override
  Future<List<WasteReport>> queryReports(
    WasteReportQuery query, {
    DateTime? referenceDate,
  }) async {
    final base = await onFetch(
      categoryFilter: query.category,
      statusFilter: query.status,
    );
    return WasteReportFilterEngine.apply(
      base,
      query,
      referenceDate: referenceDate,
    );
  }

  @override
  Future<WasteReport?> fetchReportById(String id) async {
    if (onFetchById != null) {
      return onFetchById!(id);
    }
    final all = await fetchReports();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<WasteReport> submitReport(WasteReportDraft draft) async {
    final photo = draft.photo;
    final coordinates = draft.coordinates;
    if (photo == null || coordinates == null) {
      throw ArgumentError('Photo and coordinates are required.');
    }
    final created = WasteReport(
      id: 'RPT-TEST-1',
      category: draft.category,
      description: draft.description.trim(),
      imagePath: photo.localPath ?? photo.fileName,
      imageBytes: photo.previewBytes,
      latitude: coordinates.latitude,
      longitude: coordinates.longitude,
      reportedAt: DateTime.now(),
      status: WasteReportStatus.submitted,
      locationLabel: coordinates.address ?? coordinates.areaLabel,
    );
    _changes.value++;
    return created;
  }

  @override
  Future<WasteReport> updateReportStatus({
    required String reportId,
    required WasteReportStatus status,
  }) async {
    if (onUpdateStatus != null) {
      final updated = await onUpdateStatus!(reportId, status);
      _changes.value++;
      return updated;
    }
    final existing = await fetchReportById(reportId);
    if (existing == null) {
      throw StateError('Report $reportId not found');
    }
    final updated = existing.copyWith(status: status);
    _changes.value++;
    return updated;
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
    await tester.pump();

    expect(find.text('EcoCycle', findRichText: true), findsOneWidget);
    expect(find.text('Welcome back, Maya'), findsOneWidget);
    expect(find.text('Cleanliness Overview'), findsOneWidget);
    expect(find.text('Score Unavailable'), findsOneWidget);
    expect(find.text('Awaiting Verified Data'), findsOneWidget);
    expect(find.text('N/A'), findsOneWidget);
    expect(find.text('92'), findsNothing);
    expect(find.text('Report Waste'), findsOneWidget);
    expect(find.text('Nearby Waste Hotspots'), findsOneWidget);
    expect(find.text('Oakwood Park North Gate'), findsWidgets);
    expect(find.text('Recent Reports'), findsOneWidget);
    expect(find.text('RPT-1042'), findsOneWidget);
    expect(find.text('Waste Management Tips'), findsOneWidget);
    expect(find.text('Segregation Guide'), findsOneWidget);
    expect(find.text('Rinse & dry recyclables first'), findsOneWidget);

    // Lazy tab mounting: unvisited tabs are not mounted on startup.
    expect(find.byType(FlutterMap, skipOffstage: false), findsNothing);
    expect(find.text('Waste Reports', skipOffstage: false), findsNothing);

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

    // Unvisited tabs remain unmounted until selected.
    expect(find.byType(FlutterMap, skipOffstage: false), findsNothing);
    expect(find.text('Waste Reports', skipOffstage: false), findsNothing);

    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(find.text('Waste Map'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);

    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Waste Reports'), findsOneWidget);
    expect(find.text('Oakwood Park North Gate'), findsWidgets);
    // Previously visited Map tab stays preserved offstage in IndexedStack.
    expect(find.byType(FlutterMap, skipOffstage: false), findsOneWidget);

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
    expect(find.text('Submitted'), findsOneWidget);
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
    final backingService = SampleWasteReportService();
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

    completer.complete(backingService.fetchReports());
    await tester.pumpAndSettle();

    expect(find.text('Submitted'), findsWidgets);
    expect(find.text('Under Review'), findsWidgets);
    expect(find.text('In Progress'), findsWidgets);
    expect(find.text('Resolved'), findsWidgets);
    expect(find.text('Oakwood Park North Gate'), findsOneWidget);
    expect(find.text('5th Ave Farmers Market'), findsOneWidget);

    // Tap a report card to open full WasteReportDetailsScreen, then Open on Map.
    await tester.tap(find.text('Oakwood Park North Gate'));
    await tester.pumpAndSettle();

    expect(find.byType(WasteReportDetailsScreen), findsOneWidget);
    expect(find.byType(ReportStatusTimeline), findsOneWidget);
    expect(find.byType(ReportStatusUpdaterCard), findsOneWidget);
    expect(find.text('Report Details'), findsOneWidget);
    expect(find.text('Status Timeline'), findsOneWidget);
    expect(find.text('Advance to Under Review'), findsOneWidget);
    expect(find.text('12.973850'), findsOneWidget);
    expect(find.text('77.596120'), findsOneWidget);
    expect(find.text('Open on Map'), findsOneWidget);

    await tester.ensureVisible(find.text('Open on Map'));
    await tester.tap(find.text('Open on Map'));
    await tester.pumpAndSettle();
    expect(focusedReport?.id, 'RPT-1042');
  });

  testWidgets(
      'Status tracking updates report status with loading, error retry, and sync',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final sampleReport = WasteReport(
      id: 'RPT-1042',
      category: WasteCategory.plastic,
      description: 'Overflowing plastic bottles at north gate.',
      imagePath: 'sample://oakwood_plastic_bottles.jpg',
      latitude: 12.973850,
      longitude: 77.596120,
      reportedAt: DateTime(2026, 12, 24, 9, 45),
      status: WasteReportStatus.submitted,
      locationLabel: 'Oakwood Park North Gate',
    );

    var currentReport = sampleReport;
    late Completer<WasteReport> updateCompleter;
    late _FakeWasteReportService trackingService;
    trackingService = _FakeWasteReportService(
      onFetch: ({categoryFilter, statusFilter}) async {
        if (statusFilter != null && currentReport.status != statusFilter) {
          return const [];
        }
        return [currentReport];
      },
      onFetchById: (id) async => currentReport,
      onUpdateStatus: (reportId, status) => updateCompleter.future,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportsScreen(
          reportService: trackingService,
          onViewReportOnMap: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Oakwood Park North Gate'));
    await tester.pumpAndSettle();

    // Trigger status update to Under Review and observe loading state.
    updateCompleter = Completer<WasteReport>();
    await tester.ensureVisible(find.text('Advance to Under Review'));
    await tester.tap(find.text('Advance to Under Review'));
    await tester.pump();

    expect(find.text('Saving status update...'), findsOneWidget);

    // Simulate transient error and verify retry recovers cleanly.
    updateCompleter.completeError(Exception('Update failed'));
    await tester.pumpAndSettle();

    expect(find.text('Could not update status. Please retry.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    updateCompleter = Completer<WasteReport>();
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pump();

    currentReport = currentReport.copyWith(status: WasteReportStatus.underReview);
    updateCompleter.complete(currentReport);
    await tester.pumpAndSettle();

    expect(find.text('Status updated to Under Review.'), findsOneWidget);
    expect(find.text('Advance to In Progress'), findsOneWidget);

    // Return to ReportsScreen and confirm the updated status badge is synced.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Under Review'), findsWidgets);
  });

  test('WasteReportFilterEngine handles search, combined filters, date, and sort',
      () {
    final reports = SampleWasteReports.items;
    final refNow = DateTime(2026, 12, 24, 15, 0);

    // Sort newest first vs oldest first.
    final newest = WasteReportFilterEngine.apply(
      reports,
      const WasteReportQuery(sortOrder: ReportSortOrder.newestFirst),
      referenceDate: refNow,
    );
    expect(newest.first.id, 'RPT-1042');
    expect(newest.last.id, 'RPT-1038');

    final oldest = WasteReportFilterEngine.apply(
      reports,
      const WasteReportQuery(sortOrder: ReportSortOrder.oldestFirst),
      referenceDate: refNow,
    );
    expect(oldest.first.id, 'RPT-1038');
    expect(oldest.last.id, 'RPT-1042');

    // Case-insensitive search by ID, category, and location.
    expect(
      WasteReportFilterEngine.apply(
        reports,
        const WasteReportQuery(searchQuery: '  rpt-1040 '),
      ).single.id,
      'RPT-1040',
    );
    expect(
      WasteReportFilterEngine.apply(
        reports,
        const WasteReportQuery(searchQuery: 'E-WASTE'),
      ).single.id,
      'RPT-1040',
    );
    expect(
      WasteReportFilterEngine.apply(
        reports,
        const WasteReportQuery(searchQuery: 'oakwood'),
      ).single.id,
      'RPT-1042',
    );

    // Date-based filtering: Today (2026-12-24 -> RPT-1042 & RPT-1041).
    final todayOnly = WasteReportFilterEngine.apply(
      reports,
      const WasteReportQuery(datePreset: ReportDatePreset.today),
      referenceDate: refNow,
    );
    expect(todayOnly.map((r) => r.id).toList(), ['RPT-1042', 'RPT-1041']);

    // Combined filters: Status + Category + Date + Search.
    final combined = WasteReportFilterEngine.apply(
      reports,
      const WasteReportQuery(
        status: WasteReportStatus.inProgress,
        category: WasteCategory.organic,
        datePreset: ReportDatePreset.today,
        searchQuery: 'farmers',
      ),
      referenceDate: refNow,
    );
    expect(combined.single.id, 'RPT-1041');

    // Custom date range filters inclusively across calendar bounds.
    final customRange = WasteReportFilterEngine.apply(
      reports,
      WasteReportQuery(
        datePreset: ReportDatePreset.custom,
        customDateRange: DateTimeRange(
          start: DateTime(2026, 12, 22),
          end: DateTime(2026, 12, 23),
        ),
      ),
    );
    expect(
      customRange.map((r) => r.id).toList(),
      ['RPT-1040', 'RPT-1039', 'RPT-1038'],
    );
  });

  testWidgets(
      'ReportsScreen supports search, sort, category/date/status filters, and Clear Filters',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ReportsScreen(
            reportService: SampleWasteReportService(),
            referenceDate: DateTime(2026, 12, 24, 15, 0),
            onViewReportOnMap: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5 reports in history'), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);

    // Search dynamically by location (case-insensitive).
    await tester.enterText(find.byType(TextField), 'metro');
    await tester.pumpAndSettle();
    expect(find.text('1 report in history'), findsOneWidget);
    expect(find.text('Greenwood Metro Plaza'), findsOneWidget);
    expect(find.text('Clear Filters'), findsOneWidget);

    // Clear Filters restores full history.
    await tester.ensureVisible(find.text('Clear Filters'));
    await tester.tap(find.text('Clear Filters'));
    await tester.pumpAndSettle();
    expect(find.text('5 reports in history'), findsOneWidget);

    // Toggle sort order to Oldest.
    await tester.ensureVisible(find.text('Newest'));
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect(find.text('Oldest'), findsOneWidget);
    expect(find.text('Riverside Trailhead'), findsOneWidget);

    // Filter by Category via dropdown menu + Date preset -> Empty -> Clear Filters.
    await tester.tap(find.text('All Categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paper').last);
    await tester.pumpAndSettle();
    expect(find.text('Civic Library East Lane'), findsOneWidget);

    await tester.ensureVisible(find.text('All Dates'));
    await tester.tap(find.text('All Dates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Today').last);
    await tester.pumpAndSettle();

    expect(find.text('No Reports Found'), findsOneWidget);
    await tester.tap(find.text('Clear Filters').last);
    await tester.pumpAndSettle();
    expect(find.text('5 reports in history'), findsOneWidget);
  });

  testWidgets(
      'WasteReportDetailsScreen handles loading, error, not-found, and resolved states',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var shouldThrow = true;
    var completer = Completer<WasteReport?>();
    final fakeReportService = _FakeWasteReportService(
      onFetch: ({categoryFilter, statusFilter}) async => const [],
      onFetchById: (id) => completer.future,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: WasteReportDetailsScreen(
          reportId: 'RPT-1039',
          reportService: fakeReportService,
        ),
      ),
    );

    expect(find.text('Loading Report Details'), findsOneWidget);

    // Complete with error.
    completer.completeError(Exception('Fetch failed'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to Load Report'), findsOneWidget);

    // Retry and return null (not found / empty state).
    shouldThrow = false;
    completer = Completer<WasteReport?>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Loading Report Details'), findsOneWidget);

    completer.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('Report Not Found'), findsOneWidget);

    // Render resolved report without photo across narrow and wide viewports.
    final resolvedReport = WasteReport(
      id: 'RPT-1039',
      category: WasteCategory.paper,
      description: 'Wet cardboard cartons cleared from library bay.',
      imagePath: null,
      latitude: 12.968940,
      longitude: 77.597350,
      reportedAt: DateTime(2026, 12, 23, 14, 30),
      status: WasteReportStatus.resolved,
      locationLabel: 'Civic Library East Lane',
    );
    expect(shouldThrow, isFalse);

    await tester.binding.setSurfaceSize(const Size(320, 640));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: WasteReportDetailsScreen(
          report: resolvedReport,
          mapTileProvider: _TestTileProvider(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No photo was attached to this report.'), findsOneWidget);
    expect(find.text('Resolved'), findsWidgets);
    expect(find.text('Civic Library East Lane'), findsWidgets);

    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(find.text('Status Timeline'), findsOneWidget);
    expect(find.text('Location Details'), findsOneWidget);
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
          onPickPhoto: (source) => ReportPhotoAttachment(
            source: source,
            fileName: source == PhotoSource.camera
                ? 'ecocycle_cam_01.jpg'
                : 'ecocycle_gallery_01.jpg',
            capturedAtLabel: 'Just now',
          ),
          onSubmitDraft: (draft) => submittedDraft = draft,
        ),
      ),
    );

    expect(find.text('Plastic'), findsOneWidget);
    expect(find.text('Paper'), findsOneWidget);
    expect(find.text('Organic'), findsOneWidget);
    expect(find.text('E-waste'), findsOneWidget);
    expect(find.text('Other'), findsOneWidget);

    // Automatic GPS capture starts on screen open and resolves coordinates.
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
    await tester.pumpAndSettle();

    expect(find.text('12.971599'), findsOneWidget);
    expect(find.text('77.594566'), findsOneWidget);
    expect(find.text('GPS Locked'), findsOneWidget);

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
    expect(find.text('Report Submitted'), findsOneWidget);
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
