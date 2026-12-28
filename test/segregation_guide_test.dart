import 'dart:async';

import 'package:ecocycle/data/segregation_guide_data.dart';
import 'package:ecocycle/main.dart';
import 'package:ecocycle/models/segregation_guide.dart';
import 'package:ecocycle/screens/segregation_detail_screen.dart';
import 'package:ecocycle/screens/segregation_guide_screen.dart';
import 'package:ecocycle/services/segregation_guide_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:ecocycle/widgets/segregation/segregation_category_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSegregationGuideService implements SegregationGuideService {
  _FakeSegregationGuideService({
    required this.onFetch,
  });

  final Future<List<SegregationGuideItem>> Function(SegregationGuideQuery query)
      onFetch;

  @override
  Future<List<SegregationGuideItem>> fetchGuides({
    SegregationGuideQuery query = const SegregationGuideQuery(),
  }) {
    return onFetch(query);
  }

  @override
  Future<SegregationGuideItem?> fetchByCategory(
    SegregationCategory category,
  ) async {
    final all = await onFetch(const SegregationGuideQuery());
    for (final item in all) {
      if (item.category == category) return item;
    }
    return null;
  }
}

void main() {
  testWidgets(
      'SegregationGuideScreen displays all 6 categories, search, and filters',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const SegregationGuideScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Segregation & Recycling'), findsOneWidget);
    expect(find.text('6 waste categories'), findsOneWidget);

    for (final category in SegregationCategory.values) {
      expect(find.text(category.label), findsWidgets);
    }

    // Dynamic case-insensitive search by example keyword.
    await tester.enterText(find.byType(TextField), 'LITHIUM');
    await tester.pumpAndSettle();

    expect(find.text('1 waste category'), findsOneWidget);
    expect(find.byType(SegregationCategoryCard), findsOneWidget);
    expect(find.text('E-Waste'), findsWidgets);

    // Clear search using the search bar clear icon.
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('6 waste categories'), findsOneWidget);

    // Filter by category pill.
    await tester.ensureVisible(find.text('Hazardous Waste').first);
    await tester.tap(find.text('Hazardous Waste').first);
    await tester.pumpAndSettle();

    expect(find.text('1 waste category'), findsOneWidget);
    expect(find.byType(SegregationCategoryCard), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);

    // Clear active filters via Clear pill.
    await tester.ensureVisible(find.text('Clear'));
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('6 waste categories'), findsOneWidget);
  });

  testWidgets(
      'SegregationGuideScreen handles loading, empty, and error states cleanly',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var shouldThrow = true;
    var completer = Completer<List<SegregationGuideItem>>();
    final service = _FakeSegregationGuideService(
      onFetch: (_) => completer.future,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SegregationGuideScreen(guideService: service),
      ),
    );

    expect(find.text('Loading Segregation Guide'), findsOneWidget);

    // Error state + Retry recovery.
    completer.completeError(Exception('Load error'));
    await tester.pumpAndSettle();
    expect(find.text('Unable to Load Guide'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    shouldThrow = false;
    completer = Completer<List<SegregationGuideItem>>();
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Loading Segregation Guide'), findsOneWidget);

    completer.complete(SegregationGuideData.items);
    await tester.pumpAndSettle();
    expect(shouldThrow, isFalse);
    expect(find.text('6 waste categories'), findsOneWidget);

    // Empty state via unmatched search query + Clear Filters recovery.
    final realEmptyService = _FakeSegregationGuideService(
      onFetch: (query) => const LocalSegregationGuideService().fetchGuides(
        query: query,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        key: const ValueKey('empty_test_app'),
        theme: AppTheme.light(),
        home: SegregationGuideScreen(guideService: realEmptyService),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'zzznomatchitem');
    await tester.pumpAndSettle();

    expect(find.text('No Matching Categories'), findsOneWidget);
    expect(find.text('Clear Filters'), findsOneWidget);

    await tester.tap(find.text('Clear Filters'));
    await tester.pumpAndSettle();
    expect(find.text('6 waste categories'), findsOneWidget);
  });

  testWidgets(
      'SegregationDetailScreen displays disposal steps, conditional composting, and adapts layout',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Navigate from HomeScreen -> Segregation Guide -> Wet Waste details.
    await tester.pumpWidget(const EcoCycleApp());
    await tester.ensureVisible(find.text('Segregation Guide'));
    await tester.tap(find.text('Segregation Guide'));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(SegregationCategoryCard).first);
    await tester.pumpAndSettle();

    expect(find.byType(SegregationDetailScreen), findsOneWidget);
    expect(find.text('Wet Waste'), findsWidgets);
    expect(find.text('Waste Examples'), findsOneWidget);
    expect(find.text('Step-by-Step Disposal Instructions'), findsOneWidget);
    expect(find.text('Recycling Possibilities'), findsOneWidget);
    expect(find.text('Composting Guidance'), findsOneWidget);
    expect(find.text('Important Safety Precautions'), findsOneWidget);

    // Non-compostable category (E-Waste) omits Composting Guidance card.
    final eWasteGuide = await const LocalSegregationGuideService()
        .fetchByCategory(SegregationCategory.eWaste);
    expect(eWasteGuide, isNotNull);

    await tester.binding.setSurfaceSize(const Size(320, 640));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SegregationDetailScreen(item: eWasteGuide!),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('E-Waste'), findsWidgets);
    expect(find.text('Composting Guidance'), findsNothing);
    expect(find.text('Important Safety Precautions'), findsOneWidget);

    // Wide tablet layout renders cleanly without overflow.
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(find.text('Step-by-Step Disposal Instructions'), findsOneWidget);
    expect(find.text('Recycling Possibilities'), findsOneWidget);
  });
}
