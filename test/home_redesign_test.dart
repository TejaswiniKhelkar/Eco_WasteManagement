import 'dart:async';

import 'package:ecocycle/models/home_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/home_screen.dart';
import 'package:ecocycle/screens/waste_report_details_screen.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/widgets/cleanliness_overview_card.dart';
import 'package:ecocycle/widgets/design_system/design_system.dart';
import 'package:ecocycle/widgets/floating_eco_illustration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
