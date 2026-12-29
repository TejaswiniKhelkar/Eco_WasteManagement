import 'dart:async';
import 'dart:io';

import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/ward_analytics_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/services/local_ward_analytics_service.dart';
import 'package:ecocycle/services/supabase_ward_analytics_service.dart';
import 'package:ecocycle/services/ward_analytics_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('WardAggregationEngine & WardAggregationSummary', () {
    test('counts canonical physical incidents separately from multiple linked citizen reports across all statuses',
        () {
      final now = DateTime(2026, 12, 28, 12, 0);
      const wards = [
        WardDescriptor(
          wardId: 'ward-82',
          wardName: 'Indiranagar Ward 82',
          wardCode: 'BLR-082',
          level: AdministrativeLevel.ward,
          city: 'Bengaluru',
          hasBoundary: true,
          hasCentroid: true,
        ),
        WardDescriptor(
          wardId: 'ward-83',
          wardName: 'Empty Ward 83',
          level: AdministrativeLevel.ward,
          city: 'Bengaluru',
          hasBoundary: false,
          hasCentroid: false,
        ),
      ];

      final reports = [
        // 3 citizen reports linked to the SAME canonical submitted incident
        WasteReport(
          id: 'R-1',
          incidentId: 'INC-1',
          areaId: 'ward-82',
          category: WasteCategory.plastic,
          description: 'Overflowing bin report 1',
          latitude: 12.971,
          longitude: 77.640,
          reportedAt: now.subtract(const Duration(hours: 3)),
          status: WasteReportStatus.submitted,
        ),
        WasteReport(
          id: 'R-2',
          incidentId: 'INC-1',
          areaId: 'ward-82',
          category: WasteCategory.plastic,
          description: 'Duplicate citizen report 2',
          latitude: 12.9711,
          longitude: 77.6401,
          reportedAt: now.subtract(const Duration(hours: 2)),
          status: WasteReportStatus.submitted,
        ),
        WasteReport(
          id: 'R-3',
          incidentId: 'INC-1',
          areaId: 'ward-82',
          category: WasteCategory.plastic,
          description: 'Duplicate citizen report 3',
          latitude: 12.9712,
          longitude: 77.6402,
          reportedAt: now.subtract(const Duration(hours: 1)),
          status: WasteReportStatus.submitted,
        ),
        // 1 under review
        WasteReport(
          id: 'R-4',
          incidentId: 'INC-2',
          areaId: 'ward-82',
          category: WasteCategory.eWaste,
          description: 'E-waste pile',
          latitude: 12.972,
          longitude: 77.641,
          reportedAt: now,
          status: WasteReportStatus.underReview,
        ),
        // 1 in progress (unverified cleanup proof still in_progress)
        WasteReport(
          id: 'R-5',
          incidentId: 'INC-3',
          areaId: 'ward-82',
          category: WasteCategory.organic,
          description: 'Compostable dump',
          latitude: 12.973,
          longitude: 77.642,
          reportedAt: now,
          status: WasteReportStatus.inProgress,
        ),
        // 1 verified resolved + 1 unverified resolved
        WasteReport(
          id: 'R-6',
          incidentId: 'INC-4',
          areaId: 'ward-82',
          category: WasteCategory.paper,
          description: 'Cleared & verified',
          latitude: 12.974,
          longitude: 77.643,
          reportedAt: now,
          status: WasteReportStatus.resolved,
        ),
        WasteReport(
          id: 'R-7',
          incidentId: 'INC-5',
          areaId: 'ward-82',
          category: WasteCategory.other,
          description: 'Marked resolved without authority verification record',
          latitude: 12.975,
          longitude: 77.644,
          reportedAt: now,
          status: WasteReportStatus.resolved,
        ),
      ];

      final result = WardAggregationEngine.aggregateLocalReports(
        reports: reports,
        wards: wards,
        verifiedIncidentIds: const {'INC-4'},
      );

      expect(result.wards.length, 2);

      final ward82 = result.wards.firstWhere((w) => w.wardId == 'ward-82');
      expect(ward82.totalIncidents, 5); // 5 canonical incidents, NOT 7 reports
      expect(ward82.totalCitizenReports, 7);
      expect(ward82.submittedIncidents, 1);
      expect(ward82.underReviewIncidents, 1);
      expect(ward82.inProgressIncidents, 1);
      expect(ward82.resolvedIncidents, 2);
      expect(ward82.verifiedResolvedIncidents, 1);
      expect(ward82.unverifiedResolvedIncidents, 1);
      expect(ward82.activeIncidents, 3);
      expect(ward82.hasBoundary, isTrue);
      expect(ward82.hasSufficientData, isTrue);
      expect(ward82.verifiedResolutionRatePercent, closeTo(20.0, 0.01));

      final emptyWard = result.wards.firstWhere((w) => w.wardId == 'ward-83');
      expect(emptyWard.totalIncidents, 0);
      expect(emptyWard.dataAvailability, WardDataAvailability.noIncidents);
      expect(emptyWard.verifiedResolutionRatePercent, isNull);
      expect(emptyWard.hasBoundary, isFalse);
    });

    test('guards insufficient data thresholds and keeps missing ward assignments separate without inventing wards',
        () async {
      final now = DateTime(2026, 12, 28, 10, 0);
      final service = LocalWardAnalyticsService(
        wards: const [
          WardDescriptor(wardId: 'w-small', wardName: 'Small Sample Ward'),
        ],
        verifiedIncidentIds: const {'INC-SMALL-1', 'INC-UNASS-2'},
        reportService: SampleWasteReportService(
          seedReports: [
            // Only 2 incidents in w-small (< min threshold 3)
            WasteReport(
              id: 'R-S1',
              incidentId: 'INC-SMALL-1',
              areaId: 'w-small',
              category: WasteCategory.plastic,
              description: 'Resolved sample',
              latitude: 12.97,
              longitude: 77.59,
              reportedAt: now,
              status: WasteReportStatus.resolved,
            ),
            WasteReport(
              id: 'R-S2',
              incidentId: 'INC-SMALL-2',
              areaId: 'w-small',
              category: WasteCategory.organic,
              description: 'Active sample',
              latitude: 12.971,
              longitude: 77.591,
              reportedAt: now,
              status: WasteReportStatus.submitted,
            ),
            // Two reports missing ward assignment (areaId == null)
            WasteReport(
              id: 'R-U1',
              incidentId: 'INC-UNASS-1',
              areaId: null,
              category: WasteCategory.paper,
              description: 'No ward mapped 1',
              latitude: 12.98,
              longitude: 77.60,
              reportedAt: now,
              status: WasteReportStatus.submitted,
            ),
            WasteReport(
              id: 'R-U2',
              incidentId: 'INC-UNASS-1',
              areaId: null,
              category: WasteCategory.paper,
              description: 'Duplicate unmapped report',
              latitude: 12.9801,
              longitude: 77.6001,
              reportedAt: now,
              status: WasteReportStatus.submitted,
            ),
            WasteReport(
              id: 'R-U3',
              incidentId: 'INC-UNASS-2',
              areaId: 'unknown-ward-xyz',
              category: WasteCategory.other,
              description: 'Unknown ward id',
              latitude: 12.99,
              longitude: 77.61,
              reportedAt: now,
              status: WasteReportStatus.resolved,
            ),
          ],
        ),
      );

      final result = await service.fetchWardAnalytics(
        const WardAnalyticsQuery(includeUnassignedSummary: true),
      );

      // Zero invented wards: only configured 'w-small' exists in result.wards
      expect(result.wards.length, 1);
      final smallWard = result.wards.single;
      expect(smallWard.totalIncidents, 2);
      expect(smallWard.dataAvailability, WardDataAvailability.insufficientData);
      expect(smallWard.verifiedResolutionRatePercent, isNull);

      // Unassigned reports consolidated cleanly
      final unassigned = result.unassignedSummary!;
      expect(unassigned.totalIncidents, 2);
      expect(unassigned.totalCitizenReports, 3);
      expect(unassigned.submittedIncidents, 1);
      expect(unassigned.resolvedIncidents, 1);
      expect(unassigned.verifiedResolvedIncidents, 1);
    });

    test('parses valid RPC JSON, rejects missing ward identity, clamps negatives, and excludes PII',
        () {
      final valid = WardAggregationSummary.tryFromRpcJson(const {
        'ward_id': 'w-01',
        'ward_name': 'HSR Sector 2',
        'ward_code': 'BLR-174',
        'ward_level': 'ward',
        'city': 'Bengaluru',
        'has_boundary': true,
        'has_centroid': true,
        'total_incidents': 10,
        'submitted_incidents': 2,
        'under_review_incidents': 1,
        'in_progress_incidents': 2,
        'resolved_incidents': 5,
        'verified_resolved_incidents': 4,
        'total_citizen_reports': 16,
        'last_updated_at': '2026-12-28T15:30:00Z',
        // Unexpected sensitive keys must never appear on model:
        'reporter_id': 'user-uuid-1',
        'reporter_email': 'citizen@example.com',
        'reporter_phone': '+919999999999',
        'full_name': 'Private Citizen Name',
      });

      expect(valid, isNotNull);
      expect(valid!.wardName, 'HSR Sector 2');
      expect(valid.verifiedResolvedIncidents, 4);
      expect(valid.unverifiedResolvedIncidents, 1);
      expect(valid.totalCitizenReports, 16);
      expect(valid.localitySubtitle, 'Bengaluru');
      expect(valid.verifiedResolutionRatePercent, closeTo(40.0, 0.01));

      // Missing required identity returns null
      expect(
        WardAggregationSummary.tryFromRpcJson(const {
          'ward_id': '',
          'ward_name': 'No ID',
        }),
        isNull,
      );
      expect(
        WardAggregationSummary.tryFromRpcJson(const {
          'ward_id': 'w-02',
        }),
        isNull,
      );

      // Invalid negative counts clamp cleanly without crashing
      final clamped = WardAggregationSummary.tryFromRpcJson(const {
        'ward_id': 'w-03',
        'ward_name': 'Clamped Ward',
        'total_incidents': 4,
        'resolved_incidents': 2,
        'verified_resolved_incidents': 9, // cannot exceed resolved
        'total_citizen_reports': 1, // cannot be less than canonical total
      });
      expect(clamped!.verifiedResolvedIncidents, 2);
      expect(clamped.totalCitizenReports, 4);
    });
  });

  group('SupabaseWardAnalyticsService RPC, pagination, RBAC & failure handling',
      () {
    test('rejects invalid date range and signed-out sessions as unauthorized',
        () async {
      final service = SupabaseWardAnalyticsService.testable(
        currentUserId: () => null,
        rpcCaller: (_, _) async => const [],
      );

      await expectLater(
        service.fetchWardAnalytics(
          WardAnalyticsQuery(
            since: DateTime(2026, 12, 20),
            until: DateTime(2026, 12, 10),
          ),
        ),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.invalidQuery,
          ),
        ),
      );

      await expectLater(
        service.fetchWardAnalytics(),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.unauthorized,
          ),
        ),
      );
    });

    test('paginates ward RPC rows and loads unassigned summary when requested',
        () async {
      final capturedParams = <String, Map<String, dynamic>>{};

      final service = SupabaseWardAnalyticsService.testable(
        currentUserId: () => 'auth-user-1',
        rpcCaller: (fn, params) async {
          capturedParams[fn] = params;
          if (fn == 'get_ward_incident_analytics') {
            // Limit requested = 2 -> service requests 3 to detect hasMoreWards
            return [
              {
                'ward_id': 'w-1',
                'ward_name': 'Ward One',
                'ward_level': 'ward',
                'total_incidents': 5,
                'submitted_incidents': 1,
                'under_review_incidents': 1,
                'in_progress_incidents': 1,
                'resolved_incidents': 2,
                'verified_resolved_incidents': 2,
                'total_citizen_reports': 8,
              },
              {
                'ward_id': 'w-2',
                'ward_name': 'Ward Two',
                'ward_level': 'village',
                'total_incidents': 1,
                'submitted_incidents': 1,
                'under_review_incidents': 0,
                'in_progress_incidents': 0,
                'resolved_incidents': 0,
                'verified_resolved_incidents': 0,
                'total_citizen_reports': 1,
              },
              {
                'ward_id': 'w-3',
                'ward_name': 'Ward Three',
                'ward_level': 'ward',
                'total_incidents': 0,
                'total_citizen_reports': 0,
              },
            ];
          }
          if (fn == 'get_unassigned_ward_incident_summary') {
            return [
              {
                'total_incidents': 3,
                'submitted_incidents': 2,
                'under_review_incidents': 1,
                'in_progress_incidents': 0,
                'resolved_incidents': 0,
                'verified_resolved_incidents': 0,
                'total_citizen_reports': 5,
              },
            ];
          }
          return const [];
        },
      );

      final result = await service.fetchWardAnalytics(
        const WardAnalyticsQuery(
          level: AdministrativeLevel.ward,
          includeUnassignedSummary: true,
          limit: 2,
          offset: 0,
        ),
      );

      expect(capturedParams['get_ward_incident_analytics']?['p_limit'], 3);
      expect(
        capturedParams['get_ward_incident_analytics']?['p_level'],
        'ward',
      );
      expect(result.isSupabaseBacked, isTrue);
      expect(result.hasMoreWards, isTrue);
      expect(result.wards.length, 2);
      expect(result.wards.first.verifiedResolutionRatePercent, closeTo(40.0, 0.01));
      expect(result.wards.last.verifiedResolutionRatePercent, isNull);
      expect(result.unassignedSummary?.totalIncidents, 3);
      expect(result.unassignedSummary?.totalCitizenReports, 5);
    });

    test('maps RLS/RBAC 42501, missing 0008 RPC, offline SocketException, and timeout errors cleanly',
        () async {
      final unauthorizedService = SupabaseWardAnalyticsService.testable(
        currentUserId: () => 'auth-user-2',
        rpcCaller: (_, _) async {
          throw const PostgrestException(
            message: 'Not authorized to access analytics for ward w-99.',
            code: '42501',
          );
        },
      );
      await expectLater(
        unauthorizedService.fetchWardAnalytics(
          const WardAnalyticsQuery(wardId: 'w-99'),
        ),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.unauthorized,
          ),
        ),
      );

      final missingRpcService = SupabaseWardAnalyticsService.testable(
        currentUserId: () => 'auth-user-2',
        rpcCaller: (_, _) async {
          throw const PostgrestException(
            message: 'Could not find function public.get_ward_incident_analytics',
            code: 'PGRST202',
          );
        },
      );
      await expectLater(
        missingRpcService.fetchWardAnalytics(),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.rpcNotDeployed,
          ),
        ),
      );

      final offlineService = SupabaseWardAnalyticsService.testable(
        currentUserId: () => 'auth-user-2',
        rpcCaller: (_, _) async =>
            throw const SocketException('Network unreachable'),
      );
      await expectLater(
        offlineService.fetchWardAnalytics(),
        throwsA(
          isA<WardAnalyticsException>().having(
            (e) => e.kind,
            'kind',
            WardAnalyticsFailureKind.offlineOrTimeout,
          ),
        ),
      );

      final timeoutService = SupabaseWardAnalyticsService.testable(
        currentUserId: () => 'auth-user-2',
        requestTimeout: const Duration(milliseconds: 20),
        rpcCaller: (_, _) => Future<dynamic>.delayed(
          const Duration(milliseconds: 200),
          () => const [],
        ),
      );
      await expectLater(
        timeoutService.fetchWardAnalytics(),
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
}
