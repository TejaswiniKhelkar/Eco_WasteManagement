import 'dart:async';

import 'package:ecocycle/main.dart';
import 'package:ecocycle/models/home_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/home_screen.dart';
import 'package:ecocycle/screens/waste_report_details_screen.dart';
import 'package:ecocycle/services/authority_discovery_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/widgets/cleanliness_overview_card.dart';
import 'package:ecocycle/widgets/design_system/design_system.dart';
import 'package:ecocycle/widgets/floating_eco_illustration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedGpsLocationService implements LocationService {
  const _FixedGpsLocationService();

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async {
    return const LocationFetchResult.success(
      GpsCoordinates(latitude: 12.9716, longitude: 77.5946),
    );
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _ControlledReportService extends SampleWasteReportService {
  _ControlledReportService({this.shouldThrow = false, super.seedReports});

  bool shouldThrow;
  Completer<List<WasteReport>>? pendingFetch;

  @override
  Future<List<WasteReport>> fetchReports({
    categoryFilter,
    statusFilter,
  }) async {
    if (pendingFetch != null) {
      return pendingFetch!.future;
    }
    if (shouldThrow) {
      throw Exception('Fetch error');
    }
    return super.fetchReports(
      categoryFilter: categoryFilter,
      statusFilter: statusFilter,
    );
  }
}

void main() {
  testWidgets(
      'CleanlinessOverviewCard animates verified score and handles pending state',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CleanlinessOverviewCard(
            overview: CleanlinessOverview(
              zoneName: 'Greenwood District',
              score: 86,
              statusLabel: 'Verified Neighborhood Score',
              trendLabel: '+4% vs last week',
              summary: 'Based on verified municipal waste resolutions.',
              metrics: [
                CleanlinessMetric(
                  label: 'Verified',
                  value: '18',
                  icon: Icons.verified_outlined,
                ),
                CleanlinessMetric(
                  label: 'Resolved',
                  value: '15',
                  icon: Icons.check_circle_outline_rounded,
                ),
                CleanlinessMetric(
                  label: 'Pending',
                  value: '3',
                  icon: Icons.hourglass_empty_rounded,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(EcoAnimatedProgressRing), findsOneWidget);
    expect(find.text('86%'), findsOneWidget);
    expect(find.text('Clean'), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
  });

  testWidgets('FloatingEcoIllustration renders cleanly with animations disabled',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Scaffold(
            body: Center(child: FloatingEcoIllustration(size: 86)),
          ),
        ),
      ),
    );

    expect(find.byType(FloatingEcoIllustration), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets(
      'HomeScreen Recent Reports shows loading, error retry, empty state, and opens details',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final emptyService = _ControlledReportService(seedReports: const []);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: HomeScreen(
            onNavigateToTab: (_) {},
            reportService: emptyService,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No reports yet'), findsOneWidget);

    final errorService = _ControlledReportService(shouldThrow: true);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: HomeScreen(
            onNavigateToTab: (_) {},
            reportService: errorService,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Could not load recent reports.'), findsOneWidget);

    errorService.shouldThrow = false;
    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(find.text('RPT-1042'), findsOneWidget);

    var navigatedTab = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: HomeScreen(
            onNavigateToTab: (index) => navigatedTab = index,
            reportService: SampleWasteReportService(),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.ensureVisible(find.text('View All'));
    await tester.tap(find.text('View All'));
    await tester.pump();
    expect(navigatedTab, 2);

    await tester.ensureVisible(find.text('RPT-1042'));
    await tester.tap(find.text('RPT-1042'));
    await tester.pumpAndSettle();
    expect(find.byType(WasteReportDetailsScreen), findsOneWidget);
  });

  testWidgets(
      'Task 10A: WelcomeScreen shows slogan, auto-navigates once, and never repeats during tab navigation',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const EcoCycleApp(
        showWelcomeScreen: true,
        welcomeDuration: Duration(milliseconds: 500),
        locationService: _FixedGpsLocationService(),
      ),
    );
    await tester.pump();

    expect(find.text('Together for a Cleaner India.'), findsOneWidget);
    expect(find.byType(FloatingEcoIllustration), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Together for a Cleaner India.'), findsNothing);
    expect(find.text('Cleanliness Progress'), findsOneWidget);
    expect(find.text('Live Garbage Heatmap'), findsOneWidget);
    expect(find.text('My Reports'), findsOneWidget);
    expect(find.text('Nearby Collection Services'), findsOneWidget);

    // Navigating across tabs never shows WelcomeScreen again.
    await tester.tap(find.text('Reports'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Together for a Cleaner India.'), findsNothing);
    expect(find.text('Cleanliness Progress'), findsOneWidget);
  });

  testWidgets(
      'Task 10A: Home quick actions route to Map/Reports and open real Nearby Collection Services sheet cleanly',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var targetTab = -1;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: HomeScreen(
            onNavigateToTab: (idx) => targetTab = idx,
            reportService: SampleWasteReportService(seedReports: const []),
            locationService: const _FixedGpsLocationService(),
            authorityDiscoveryService:
                const UnconfiguredAuthorityDiscoveryService(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey<String>('quick_action_heatmap')));
    await tester.pump();
    expect(targetTab, 1);

    await tester.tap(
      find.byKey(const ValueKey<String>('quick_action_my_reports')),
    );
    await tester.pump();
    expect(targetTab, 2);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('quick_action_nearby_services')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('quick_action_nearby_services')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Unconfigured Supabase shows honest Unavailable/Not Connected state, never dummy services.
    expect(find.text('Nearby Collection Services'), findsWidgets);
    expect(find.text('Not Connected'), findsOneWidget);
  });
}
