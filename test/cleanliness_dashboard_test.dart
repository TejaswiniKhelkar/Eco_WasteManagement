import 'dart:async';
import 'dart:io';

import 'package:ecocycle/models/cleanliness_dashboard_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/ward_analytics_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/auth/auth_gate.dart';
import 'package:ecocycle/screens/auth/auth_status_screens.dart';
import 'package:ecocycle/screens/cleanliness_dashboard_screen.dart';
import 'package:ecocycle/screens/map_screen.dart';
import 'package:ecocycle/services/auth_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/ward_analytics_service.dart';
import 'package:ecocycle/services/ward_trends_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

class _StubLocationService implements LocationService {
  const _StubLocationService();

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

class _FakeWardAnalyticsService implements WardAnalyticsService {
  _FakeWardAnalyticsService(this.handler);

  Future<WardAnalyticsResult> Function(WardAnalyticsQuery query) handler;
  final List<WardAnalyticsQuery> recordedQueries = [];

  @override
  Future<WardAnalyticsResult> fetchWardAnalytics([
    WardAnalyticsQuery query = const WardAnalyticsQuery(),
  ]) {
    recordedQueries.add(query);
    return handler(query);
  }
}

class _FakeWardTrendsService implements WardTrendsService {
  _FakeWardTrendsService(this.handler);

  Future<List<CleanlinessTrendPoint>> Function({
    String? wardId,
    TrendGranularity granularity,
    WasteReportStatus? statusFilter,
    DateTime? since,
    DateTime? until,
  }) handler;

  final List<(String?, TrendGranularity, WasteReportStatus?)> calls = [];

  @override
  Future<List<CleanlinessTrendPoint>> fetchTrends({
    String? wardId,
    TrendGranularity granularity = TrendGranularity.daily,
    WasteReportStatus? statusFilter,
    DateTime? since,
    DateTime? until,
    int limit = 30,
  }) {
    calls.add((wardId, granularity, statusFilter));
    return handler(
      wardId: wardId,
      granularity: granularity,
      statusFilter: statusFilter,
      since: since,
      until: until,
    );
  }
}

class _StaticSessionAuthService implements AuthService {
  _StaticSessionAuthService(this._session);

  final AuthUserSession _session;
  final StreamController<AuthSessionEvent> _controller =
      StreamController<AuthSessionEvent>.broadcast();

  @override
  String? get currentUserId => _session.userId;

  @override
  String? get currentUserEmail => _session.email;

  @override
  bool get isSignedIn => true;

  @override
  bool get hasExpiredSession => false;

  @override
  Stream<AuthSessionEvent> get authStateChanges => _controller.stream;

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {}

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<List<AppUserRole>> fetchCurrentRoles() async => _session.roles;

  @override
  Future<UserProfile?> fetchCurrentProfile() async => _session.profile;

  @override
  Future<UserProfile> updateCurrentProfile({
    required String fullName,
    String? phone,
  }) async =>
      _session.profile;

  @override
  Future<List<AuthorityMembership>> fetchAuthorityMemberships() async =>
      _session.authorityMemberships;

  @override
  Future<List<TeamMembership>> fetchTeamMemberships() async =>
      _session.teamMemberships;
}

AuthUserSession _makeSession({
  required AppUserRole role,
  bool isActive = true,
  List<AuthorityMembership> authorities = const [],
  List<TeamMembership> teams = const [],
}) {
  return AuthUserSession(
    userId: 'user-${role.apiKey}',
    email: '${role.apiKey}@ecocycle.test',
    profile: UserProfile(
      id: 'user-${role.apiKey}',
      fullName: 'Test ${role.label}',
      isActive: isActive,
    ),
    roles: [role],
    authorityMemberships: authorities,
    teamMemberships: teams,
  );
}

WardAggregationSummary _sampleWard({
  required String id,
  required String name,
  String? code,
  int total = 10,
  int submitted = 1,
  int underReview = 1,
  int inProgress = 0,
  int resolved = 8,
  int verifiedResolved = 8,
  int citizenReports = 14,
  bool hasBoundary = true,
  DateTime? lastUpdatedAt,
}) {
  return WardAggregationSummary(
    wardId: id,
    wardName: name,
    wardCode: code,
    level: AdministrativeLevel.ward,
    city: 'Bengaluru',
    totalIncidents: total,
    submittedIncidents: submitted,
    underReviewIncidents: underReview,
    inProgressIncidents: inProgress,
    resolvedIncidents: resolved,
    verifiedResolvedIncidents: verifiedResolved,
    totalCitizenReports: citizenReports,
    hasBoundary: hasBoundary,
    lastUpdatedAt: lastUpdatedAt,
  );
}

Widget _wrapScreen(Widget child) {
  return MaterialApp(
    theme: AppTheme.light(),
    home: child,
  );
}

void main() {
  final now = DateTime(2026, 12, 30, 10, 0);

  group('CleanlinessIndicatorCalculator & Models', () {
    test(
        'separates Cleanliness Index from Verified Resolution Rate and enforces Insufficient Data below 5 incidents',
        () {
      // 4 incidents (>=3 allows Verified Resolution Rate = 100%, but <5 requires Cleanliness Index = null)
      final smallWard = _sampleWard(
        id: 'w-small',
        name: 'Small Ward',
        total: 4,
        submitted: 0,
        underReview: 0,
        inProgress: 0,
        resolved: 4,
        verifiedResolved: 4,
        lastUpdatedAt: now,
      );
      final smallEval = CleanlinessIndicatorCalculator.evaluateWard(smallWard);
      expect(smallEval.verifiedResolutionRatePercent, 100.0);
      expect(smallEval.cleanlinessScore, isNull);
      expect(smallEval.confidence, CleanlinessConfidence.insufficient);
      expect(smallEval.statusHeadline, 'Insufficient Data');

      // 10 incidents with unverified resolutions (8 resolved, only 4 verified):
      // verifiedRatio = 0.4, active = 2 -> clearanceRatio = 0.8, integrity = 4/8 = 0.5
      // index = (0.50*0.4 + 0.35*0.8 + 0.15*0.5) * 100 = (0.20 + 0.28 + 0.075)*100 = 55.5
      final mixedWard = _sampleWard(
        id: 'w-mixed',
        name: 'Mixed Verification Ward',
        total: 10,
        submitted: 1,
        underReview: 1,
        inProgress: 0,
        resolved: 8,
        verifiedResolved: 4,
        lastUpdatedAt: now,
      );
      final mixedEval = CleanlinessIndicatorCalculator.evaluateWard(mixedWard);
      expect(mixedEval.verifiedResolutionRatePercent, closeTo(40.0, 0.01));
      expect(mixedEval.cleanlinessScore, closeTo(55.5, 0.05));
      expect(mixedEval.cleanlinessScore, isNot(mixedEval.verifiedResolutionRatePercent));
      expect(mixedEval.confidence, CleanlinessConfidence.low);

      // Missing timestamp must return Insufficient Data even with >= 5 incidents
      final noTimestampWard = _sampleWard(
        id: 'w-notime',
        name: 'No Timestamp Ward',
        total: 12,
        lastUpdatedAt: null,
      );
      expect(
        CleanlinessIndicatorCalculator.evaluateWard(noTimestampWard)
            .cleanlinessScore,
        isNull,
      );
    });

    test('computes overall summary with separate citizen reports and unassigned ward coverage', () {
      final w1 = _sampleWard(
        id: 'w1',
        name: 'Indiranagar',
        total: 10,
        submitted: 1,
        underReview: 1,
        inProgress: 0,
        resolved: 8,
        verifiedResolved: 8,
        citizenReports: 16,
        hasBoundary: true,
        lastUpdatedAt: now,
      );
      final w2 = _sampleWard(
        id: 'w2',
        name: 'Koramangala',
        total: 3,
        submitted: 1,
        underReview: 0,
        inProgress: 1,
        resolved: 1,
        verifiedResolved: 0,
        citizenReports: 5,
        hasBoundary: false,
        lastUpdatedAt: now,
      );
      const unassigned = UnassignedWardSummary(
        totalIncidents: 2,
        submittedIncidents: 2,
        underReviewIncidents: 0,
        inProgressIncidents: 0,
        resolvedIncidents: 0,
        verifiedResolvedIncidents: 0,
        totalCitizenReports: 3,
      );

      final overall = CleanlinessIndicatorCalculator.evaluateOverall(
        wards: [w1, w2],
        unassignedSummary: unassigned,
      );
      expect(overall.totalIncidents, 13);
      expect(overall.activeIncidents, 4);
      expect(overall.verifiedResolvedIncidents, 8);
      expect(overall.totalCitizenReports, 21);
      expect(overall.unassignedIncidents, 2);
      // 13 ward-assigned / (13 + 2) total incidents = 86.67%
      expect(overall.assignedWardCoveragePercent, closeTo(86.67, 0.1));
      expect(overall.wardsWithSufficientData, 1);
    });

    test('sorts wards by count and resolution rate keeping Insufficient Data wards last', () {
      final a = CleanlinessIndicatorCalculator.evaluateWard(
        _sampleWard(
          id: 'w-a',
          name: 'Alpha',
          total: 20,
          submitted: 5,
          underReview: 5,
          inProgress: 0,
          resolved: 10,
          verifiedResolved: 10, // 50%
          lastUpdatedAt: now,
        ),
      );
      final b = CleanlinessIndicatorCalculator.evaluateWard(
        _sampleWard(
          id: 'w-b',
          name: 'Beta',
          total: 10,
          submitted: 1,
          underReview: 0,
          inProgress: 0,
          resolved: 9,
          verifiedResolved: 9, // 90%
          lastUpdatedAt: now,
        ),
      );
      final c = CleanlinessIndicatorCalculator.evaluateWard(
        _sampleWard(
          id: 'w-c',
          name: 'Gamma',
          total: 2, // Insufficient Data for rate & score
          submitted: 0,
          underReview: 0,
          inProgress: 0,
          resolved: 2,
          verifiedResolved: 2,
          lastUpdatedAt: now,
        ),
      );

      final byCountDesc = CleanlinessIndicatorCalculator.sortIndicators(
        [b, c, a],
        sortBy: WardSortField.incidentCount,
        descending: true,
      );
      expect(byCountDesc.map((e) => e.summary.wardId), ['w-a', 'w-b', 'w-c']);

      final byRateDesc = CleanlinessIndicatorCalculator.sortIndicators(
        [a, c, b],
        sortBy: WardSortField.resolutionRate,
        descending: true,
      );
      expect(byRateDesc.map((e) => e.summary.wardId), ['w-b', 'w-a', 'w-c']);

      final byRateAsc = CleanlinessIndicatorCalculator.sortIndicators(
        [b, c, a],
        sortBy: WardSortField.resolutionRate,
        descending: false,
      );
      expect(byRateAsc.map((e) => e.summary.wardId), ['w-a', 'w-b', 'w-c']);
    });

    test('handles zero incidents, zero resolved incidents, zero verified resolutions, and all verified boundary', () {
      // 1. Zero incidents -> Insufficient Data (null)
      expect(
        CleanlinessIndicatorCalculator.computeCleanlinessIndex(
          totalIncidents: 0,
          activeIncidents: 0,
          resolvedIncidents: 0,
          verifiedResolvedIncidents: 0,
          hasTimestamp: true,
        ),
        isNull,
      );

      // 2. Zero resolved incidents -> must NOT award 15 verification points!
      final zeroResolved = CleanlinessIndicatorCalculator.computeCleanlinessIndex(
        totalIncidents: 10,
        activeIncidents: 10,
        resolvedIncidents: 0,
        verifiedResolvedIncidents: 0,
        hasTimestamp: true,
      );
      expect(zeroResolved, 0.0);

      // 3. Zero verified resolutions even when all 10 are resolved unverified
      final zeroVerified = CleanlinessIndicatorCalculator.computeCleanlinessIndex(
        totalIncidents: 10,
        activeIncidents: 0,
        resolvedIncidents: 10,
        verifiedResolvedIncidents: 0,
        hasTimestamp: true,
      );
      // 50*0 + 35*1 + 15*0 = 35.0
      expect(zeroVerified, closeTo(35.0, 0.001));

      // 4. All incidents verified resolved -> 100.0
      final allVerified = CleanlinessIndicatorCalculator.computeCleanlinessIndex(
        totalIncidents: 10,
        activeIncidents: 0,
        resolvedIncidents: 10,
        verifiedResolvedIncidents: 10,
        hasTimestamp: true,
      );
      expect(allVerified, closeTo(100.0, 0.001));
    });

    test('rejects negative and inconsistent backend counts and bounds valid indices to [0, 100]', () {
      // Negative counts -> null
      expect(
        CleanlinessIndicatorCalculator.computeCleanlinessIndex(
          totalIncidents: 10,
          activeIncidents: -1,
          resolvedIncidents: 11,
          verifiedResolvedIncidents: 0,
          hasTimestamp: true,
        ),
        isNull,
      );

      // More verified cleanups than resolved -> null
      expect(
        CleanlinessIndicatorCalculator.computeCleanlinessIndex(
          totalIncidents: 10,
          activeIncidents: 2,
          resolvedIncidents: 8,
          verifiedResolvedIncidents: 9,
          hasTimestamp: true,
        ),
        isNull,
      );

      // Active + resolved != total -> null
      expect(
        CleanlinessIndicatorCalculator.computeCleanlinessIndex(
          totalIncidents: 10,
          activeIncidents: 5,
          resolvedIncidents: 6,
          verifiedResolvedIncidents: 4,
          hasTimestamp: true,
        ),
        isNull,
      );
      expect(
        CleanlinessIndicatorCalculator.computeCleanlinessIndex(
          totalIncidents: 10,
          activeIncidents: 0,
          resolvedIncidents: 0,
          verifiedResolvedIncidents: 0,
          hasTimestamp: true,
        ),
        isNull,
      );

      // Inconsistent WardAggregationSummary returns Insufficient Data in evaluateWard & evaluateOverall
      final corruptWard = _sampleWard(
        id: 'w-corrupt',
        name: 'Corrupt Counts Ward',
        total: 8,
        submitted: 4,
        underReview: 4,
        inProgress: 0,
        resolved: 5, // 8 + 5 != 8
        verifiedResolved: 5,
        lastUpdatedAt: now,
      );
      final corruptEval = CleanlinessIndicatorCalculator.evaluateWard(corruptWard);
      expect(corruptEval.cleanlinessScore, isNull);
      expect(corruptEval.verifiedResolutionRatePercent, isNull);
      expect(corruptEval.confidence, CleanlinessConfidence.insufficient);

      final corruptOverall = CleanlinessIndicatorCalculator.evaluateOverall(
        wards: [corruptWard],
      );
      expect(corruptOverall.cleanlinessScore, isNull);
      expect(corruptOverall.confidence, CleanlinessConfidence.insufficient);

      // Boundary verification between 0 and 100 across varied distributions
      for (var active = 0; active <= 10; active++) {
        final resolved = 10 - active;
        for (var verified = 0; verified <= resolved; verified++) {
          final score = CleanlinessIndicatorCalculator.computeCleanlinessIndex(
            totalIncidents: 10,
            activeIncidents: active,
            resolvedIncidents: resolved,
            verifiedResolvedIncidents: verified,
            hasTimestamp: true,
          );
          expect(score, isNotNull);
          expect(score!, inInclusiveRange(0.0, 100.0));
        }
      }
    });

    test('computes verification integrity safely across zero, partial, full, and overflowing inputs', () {
      expect(
        CleanlinessIndicatorCalculator.computeVerificationIntegrity(
          resolvedIncidents: 0,
          verifiedResolvedIncidents: 0,
        ),
        0.0,
      );
      expect(
        CleanlinessIndicatorCalculator.computeVerificationIntegrity(
          resolvedIncidents: -3,
          verifiedResolvedIncidents: 2,
        ),
        0.0,
      );
      expect(
        CleanlinessIndicatorCalculator.computeVerificationIntegrity(
          resolvedIncidents: 8,
          verifiedResolvedIncidents: 0,
        ),
        0.0,
      );
      expect(
        CleanlinessIndicatorCalculator.computeVerificationIntegrity(
          resolvedIncidents: 8,
          verifiedResolvedIncidents: 4,
        ),
        closeTo(0.5, 0.0001),
      );
      expect(
        CleanlinessIndicatorCalculator.computeVerificationIntegrity(
          resolvedIncidents: 10,
          verifiedResolvedIncidents: 10,
        ),
        1.0,
      );
      expect(
        CleanlinessIndicatorCalculator.computeVerificationIntegrity(
          resolvedIncidents: 5,
          verifiedResolvedIncidents: 9,
        ),
        1.0,
      );
    });
  });

  group('WardTrendsService & CleanlinessTrendPoint', () {
    test('LocalWardTrendsService deduplicates canonical incidents and supports daily/weekly/monthly', () async {
      final reports = [
        WasteReport(
          id: 'r1',
          incidentId: 'inc-1',
          areaId: 'w1',
          category: WasteCategory.plastic,
          description: 'Same pile 1',
          latitude: 12.97,
          longitude: 77.59,
          reportedAt: DateTime(2026, 12, 21, 9, 0),
          status: WasteReportStatus.resolved,
        ),
        WasteReport(
          id: 'r2',
          incidentId: 'inc-1',
          areaId: 'w1',
          category: WasteCategory.plastic,
          description: 'Same pile duplicate',
          latitude: 12.97,
          longitude: 77.59,
          reportedAt: DateTime(2026, 12, 21, 11, 0),
          status: WasteReportStatus.resolved,
        ),
        WasteReport(
          id: 'r3',
          incidentId: 'inc-2',
          areaId: 'w1',
          category: WasteCategory.organic,
          description: 'Unverified cleanup',
          latitude: 12.98,
          longitude: 77.60,
          reportedAt: DateTime(2026, 12, 22, 10, 0),
          status: WasteReportStatus.resolved,
        ),
      ];

      final service = LocalWardTrendsService(
        reportService: SampleWasteReportService(seedReports: reports),
        verifiedIncidentIds: {'inc-1'},
      );

      final daily = await service.fetchTrends(
        wardId: 'w1',
        granularity: TrendGranularity.daily,
      );
      expect(daily.length, 2);
      expect(daily[0].reportedIncidents, 1);
      expect(daily[0].citizenReportsCount, 2);
      expect(daily[0].verifiedResolvedIncidents, 1);
      expect(daily[1].verifiedResolvedIncidents, 0);
      expect(daily[1].unverifiedResolvedIncidents, 1);

      final monthly = await service.fetchTrends(
        wardId: 'w1',
        granularity: TrendGranularity.monthly,
      );
      expect(monthly.length, 1);
      expect(monthly.first.reportedIncidents, 2);
      expect(monthly.first.verifiedResolvedIncidents, 1);
    });

    test('SupabaseWardTrendsService enforces auth, validates query, ignores malformed rows, and maps RPC errors', () async {
      final unauth = SupabaseWardTrendsService.testable(
        (_, _) async => const [],
        currentUserId: () => null,
      );
      expect(
        () => unauth.fetchTrends(),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.unauthorized,
          ),
        ),
      );

      final valid = SupabaseWardTrendsService.testable(
        (fn, params) async {
          expect(fn, 'get_ward_cleanliness_trends');
          return [
            {
              'bucket_start': '2026-12-28T00:00:00Z',
              'reported_incidents': 4,
              'verified_resolved_incidents': 3,
              'unverified_resolved_incidents': 1,
              'citizen_reports_count': 6,
            },
            {
              'bucket_start': 'not-a-date', // invalid ignored
              'reported_incidents': 99,
            },
          ];
        },
        currentUserId: () => 'auth-user-1',
      );

      final parsed = await valid.fetchTrends(granularity: TrendGranularity.weekly);
      expect(parsed.length, 1);
      expect(parsed.first.reportedIncidents, 4);
      expect(parsed.first.verifiedResolvedIncidents, 3);
      expect(parsed.first.citizenReportsCount, 6);

      final denied = SupabaseWardTrendsService.testable(
        (_, _) async => throw const PostgrestException(
          message: 'Citizen role cannot inspect trends',
          code: '42501',
        ),
        currentUserId: () => 'auth-user-1',
      );
      expect(
        () => denied.fetchTrends(),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.unauthorized,
          ),
        ),
      );

      final undeployed = SupabaseWardTrendsService.testable(
        (_, _) async => throw const PostgrestException(
          message: 'Could not find function get_ward_cleanliness_trends',
          code: 'PGRST202',
        ),
        currentUserId: () => 'auth-user-1',
      );
      expect(
        () => undeployed.fetchTrends(),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.rpcNotDeployed,
          ),
        ),
      );

      final offline = SupabaseWardTrendsService.testable(
        (_, _) async => throw const SocketException('Network down'),
        currentUserId: () => 'auth-user-1',
      );
      expect(
        () => offline.fetchTrends(),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.offlineOrTimeout,
          ),
        ),
      );
    });
  });

  group('CleanlinessDashboardScreen RBAC & UI Integration', () {
    testWidgets('blocks citizen users with Access Denied without invoking analytics services', (tester) async {
      var analyticsCalled = false;
      var trendsCalled = false;

      final citizenSession = _makeSession(role: AppUserRole.citizen);
      await tester.pumpWidget(
        _wrapScreen(
          CleanlinessDashboardScreen(
            session: citizenSession,
            analyticsService: _FakeWardAnalyticsService((_) async {
              analyticsCalled = true;
              throw StateError('Should not be called');
            }),
            trendsService: _FakeWardTrendsService(({
              wardId,
              granularity = TrendGranularity.daily,
              statusFilter,
              since,
              until,
            }) async {
              trendsCalled = true;
              return const [];
            }),
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('dashboard_unauthorized_view')), findsOneWidget);
      expect(find.text('Access Denied'), findsOneWidget);
      expect(analyticsCalled, isFalse);
      expect(trendsCalled, isFalse);
    });

    testWidgets('blocks unlinked municipal authority accounts cleanly', (tester) async {
      final unlinkedAuthority = _makeSession(
        role: AppUserRole.municipalAuthority,
        authorities: const [],
      );
      await tester.pumpWidget(
        _wrapScreen(
          CleanlinessDashboardScreen(
            session: unlinkedAuthority,
            analyticsService: _FakeWardAnalyticsService(
              (_) async => const WardAnalyticsResult(
                wards: [],
                hasMoreWards: false,
                isSupabaseBacked: true,
              ),
            ),
            trendsService: _FakeWardTrendsService(({
              wardId,
              granularity = TrendGranularity.daily,
              statusFilter,
              since,
              until,
            }) async => const []),
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Access Denied'), findsOneWidget);
    });

    testWidgets('renders KPIs, Cleanliness Index, Methodology, Insufficient Data wards, Trends & Ward comparison', (tester) async {
      final wards = [
        _sampleWard(
          id: 'ward-1',
          name: 'Indiranagar Ward 82',
          code: 'BLR-082',
          total: 12,
          submitted: 2,
          underReview: 1,
          inProgress: 1,
          resolved: 8,
          verifiedResolved: 7,
          citizenReports: 19,
          hasBoundary: true,
          lastUpdatedAt: now,
        ),
        _sampleWard(
          id: 'ward-2',
          name: 'Ulsoor Ward 90',
          code: 'BLR-090',
          total: 3, // Insufficient Data for Cleanliness Score (<5), 67% Res. Rate
          submitted: 1,
          underReview: 0,
          inProgress: 0,
          resolved: 2,
          verifiedResolved: 2,
          citizenReports: 4,
          hasBoundary: false,
          lastUpdatedAt: now,
        ),
      ];

      const unassigned = UnassignedWardSummary(
        totalIncidents: 2,
        submittedIncidents: 2,
        underReviewIncidents: 0,
        inProgressIncidents: 0,
        resolvedIncidents: 0,
        verifiedResolvedIncidents: 0,
        totalCitizenReports: 3,
      );

      final analyticsService = _FakeWardAnalyticsService((query) async {
        final filtered = query.wardId == null
            ? wards
            : wards.where((w) => w.wardId == query.wardId).toList();
        return WardAnalyticsResult(
          wards: filtered,
          unassignedSummary: query.includeUnassignedSummary ? unassigned : null,
          hasMoreWards: false,
          isSupabaseBacked: true,
        );
      });

      final trendsService = _FakeWardTrendsService(({
        wardId,
        granularity = TrendGranularity.daily,
        statusFilter,
        since,
        until,
      }) async {
        return [
          CleanlinessTrendPoint(
            bucketStart: now.subtract(const Duration(days: 2)),
            reportedIncidents: 6,
            verifiedResolvedIncidents: 4,
            unverifiedResolvedIncidents: 1,
            citizenReportsCount: 9,
          ),
          CleanlinessTrendPoint(
            bucketStart: now,
            reportedIncidents: 4,
            verifiedResolvedIncidents: 5,
            unverifiedResolvedIncidents: 0,
            citizenReportsCount: 6,
          ),
        ];
      });

      final authSession = _makeSession(
        role: AppUserRole.municipalAuthority,
        authorities: const [
          AuthorityMembership(
            authorityId: 'auth-1',
            authorityName: 'BBMP East Zone',
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapScreen(
          CleanlinessDashboardScreen(
            session: authSession,
            analyticsService: analyticsService,
            trendsService: trendsService,
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // KPIs & Separate Citizen Reports + Unassigned Banner
      expect(find.byKey(const ValueKey('kpi_total_incidents')), findsOneWidget);
      expect(find.byKey(const ValueKey('kpi_citizen_reports')), findsOneWidget);
      expect(find.text('15'), findsOneWidget); // 12 + 3 canonical incidents
      expect(find.text('23'), findsOneWidget); // 19 + 4 citizen reports
      expect(find.byKey(const ValueKey('unassigned_ward_banner')), findsOneWidget);
      expect(find.textContaining('2 unassigned-ward incidents'), findsOneWidget);

      // Cleanliness Index & Methodology toggle
      expect(find.byKey(const ValueKey('cleanliness_indicator_card')), findsOneWidget);
      expect(find.textContaining('Operational Cleanliness Index'), findsWidgets);
      expect(find.text('Total Canonical Incidents'), findsOneWidget);
      expect(find.text('Total Citizen Reports'), findsOneWidget);
      expect(find.textContaining('Verified Resolution Rate'), findsWidgets);
      await tester.ensureVisible(
        find.byKey(const ValueKey('toggle_methodology_button')),
      );
      await tester.tap(find.byKey(const ValueKey('toggle_methodology_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('methodology_details_panel')), findsOneWidget);
      expect(
        find.textContaining('50% Verified Resolution'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'incident resolution and verification performance, not a direct physical measurement of environmental cleanliness',
        ),
        findsOneWidget,
      );

      // Insufficient Data badge clearly visible on small ward
      expect(find.text('Indiranagar Ward 82'), findsOneWidget);
      expect(find.text('Ulsoor Ward 90'), findsOneWidget);
      expect(find.text('Insufficient Data'), findsWidgets);

      // Switch Trend granularity -> Weekly
      await tester.ensureVisible(
        find.byKey(const ValueKey('trend_granularity_weekly')),
      );
      await tester.tap(find.byKey(const ValueKey('trend_granularity_weekly')));
      await tester.pumpAndSettle();
      expect(
        trendsService.calls.any((c) => c.$2 == TrendGranularity.weekly),
        isTrue,
      );

      // Filter by status -> Resolved
      await tester.ensureVisible(
        find.byKey(const ValueKey('status_filter_resolved')),
      );
      await tester.tap(find.byKey(const ValueKey('status_filter_resolved')));
      await tester.pumpAndSettle();
      expect(
        trendsService.calls.any((c) => c.$3 == WasteReportStatus.resolved),
        isTrue,
      );

      // Date preset -> 7D
      await tester.ensureVisible(
        find.byKey(const ValueKey('date_preset_7D')),
      );
      await tester.tap(find.byKey(const ValueKey('date_preset_7D')));
      await tester.pumpAndSettle();
      expect(analyticsService.recordedQueries.length, greaterThanOrEqualTo(2));

      // Sort toggle direction + sort field
      await tester.ensureVisible(
        find.byKey(const ValueKey('ward_sort_direction_button')),
      );
      await tester.tap(find.byKey(const ValueKey('ward_sort_direction_button')));
      await tester.pumpAndSettle();

      // Open Waste Map via ward button
      await tester.ensureVisible(
        find.byKey(const ValueKey('ward_map_btn_ward-1')),
      );
      await tester.tap(find.byKey(const ValueKey('ward_map_btn_ward-1')));
      await tester.pumpAndSettle();
      expect(find.byType(MapScreen), findsOneWidget);
    });

    testWidgets('handles loading, empty state, error retry, and narrow/tablet responsiveness cleanly', (tester) async {
      final completer = Completer<WardAnalyticsResult>();
      final adminSession = _makeSession(role: AppUserRole.admin);

      var failNext = true;
      final analyticsService = _FakeWardAnalyticsService((_) {
        if (!completer.isCompleted) return completer.future;
        if (failNext) {
          failNext = false;
          throw const WardAnalyticsException(
            kind: WardAnalyticsFailureKind.offlineOrTimeout,
            message: 'Simulated offline connection.',
          );
        }
        return Future.value(
          const WardAnalyticsResult(
            wards: [],
            unassignedSummary: UnassignedWardSummary.empty(),
            hasMoreWards: false,
            isSupabaseBacked: false,
          ),
        );
      });

      await tester.pumpWidget(
        _wrapScreen(
          CleanlinessDashboardScreen(
            session: adminSession,
            analyticsService: analyticsService,
            trendsService: _FakeWardTrendsService(({
              wardId,
              granularity = TrendGranularity.daily,
              statusFilter,
              since,
              until,
            }) async => const []),
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );

      // Loading indicator visible initially
      expect(find.byKey(const ValueKey('dashboard_loading_state')), findsOneWidget);

      // Complete first call with error
      completer.completeError(
        const WardAnalyticsException(
          kind: WardAnalyticsFailureKind.offlineOrTimeout,
          message: 'Simulated offline connection.',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('dashboard_error_view')), findsOneWidget);
      expect(find.text('Simulated offline connection.'), findsOneWidget);

      // Tap Retry once -> triggers next offline error; then retry -> succeeds with empty state
      failNext = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dashboard_empty_view')), findsOneWidget);
      expect(find.text('No Ward Incident Data'), findsOneWidget);

      // Test responsive tablet width (1100x820) and narrow mobile width (320x720) without overflow
      final wardList = [
        _sampleWard(
          id: 'w-resp',
          name: 'Responsive Ward 1',
          total: 8,
          submitted: 1,
          underReview: 1,
          inProgress: 0,
          resolved: 6,
          verifiedResolved: 6,
          lastUpdatedAt: now,
        ),
      ];
      final populatedService = _FakeWardAnalyticsService(
        (_) async => WardAnalyticsResult(
          wards: wardList,
          hasMoreWards: false,
          isSupabaseBacked: true,
        ),
      );

      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final size in [const Size(1100, 820), const Size(320, 720)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          _wrapScreen(
            CleanlinessDashboardScreen(
              key: ValueKey('responsive_${size.width.toInt()}'),
              session: adminSession,
              analyticsService: populatedService,
              trendsService: _FakeWardTrendsService(({
                wardId,
                granularity = TrendGranularity.daily,
                statusFilter,
                since,
                until,
              }) async => [
                CleanlinessTrendPoint(
                  bucketStart: now,
                  reportedIncidents: 3,
                  verifiedResolvedIncidents: 2,
                  unverifiedResolvedIncidents: 0,
                  citizenReportsCount: 4,
                ),
              ]),
              locationService: const _StubLocationService(),
              mapTileProvider: _TestTileProvider(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Responsive Ward 1'), findsOneWidget);
      }

      await tester.binding.setSurfaceSize(null);
    });

    testWidgets('AuthGate routes authorized Admin through PrivilegedWorkspaceScreen to CleanlinessDashboardScreen', (tester) async {
      final adminSession = _makeSession(role: AppUserRole.admin);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AuthGate(
            authService: _StaticSessionAuthService(adminSession),
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
            wardAnalyticsService: _FakeWardAnalyticsService(
              (_) async => WardAnalyticsResult(
                wards: [
                  _sampleWard(
                    id: 'w-gate',
                    name: 'Gate Verified Ward',
                    total: 6,
                    submitted: 1,
                    underReview: 1,
                    inProgress: 0,
                    resolved: 4,
                    verifiedResolved: 4,
                    lastUpdatedAt: now,
                  ),
                ],
                hasMoreWards: false,
                isSupabaseBacked: true,
              ),
            ),
            wardTrendsService: _FakeWardTrendsService(({
              wardId,
              granularity = TrendGranularity.daily,
              statusFilter,
              since,
              until,
            }) async => const []),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PrivilegedWorkspaceScreen), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('open_cleanliness_dashboard_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CleanlinessDashboardScreen), findsOneWidget);
      expect(find.text('Gate Verified Ward'), findsOneWidget);
    });
  });
}
