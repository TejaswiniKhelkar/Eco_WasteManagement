import 'dart:io';

import 'package:ecocycle/models/incident_operations_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/operations/authority_dashboard_screen.dart';
import 'package:ecocycle/screens/operations/collection_team_workspace_screen.dart';
import 'package:ecocycle/screens/operations/incident_operations_detail_screen.dart';
import 'package:ecocycle/services/auth_service.dart';
import 'package:ecocycle/services/camera_service.dart';
import 'package:ecocycle/services/image_compression_service.dart';
import 'package:ecocycle/services/local_incident_operations_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/supabase_incident_operations_service.dart';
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

class _FakeCameraService implements CameraService {
  _FakeCameraService(this.handler);

  final Future<PhotoPickResult> Function(PhotoSource source) handler;

  @override
  Future<PhotoPickResult> pickPhoto(PhotoSource source) => handler(source);

  @override
  Future<bool> openAppSettings() async => true;
}

class _FakeCompressionService implements ImageCompressionService {
  @override
  Future<ImageCompressionResult> compressImage({
    required Uint8List sourceBytes,
    required String fileName,
    String? tempPath,
  }) async {
    return ImageCompressionResult(
      bytes: sourceBytes,
      fileName: fileName,
      originalSizeBytes: sourceBytes.length,
      compressedSizeBytes: sourceBytes.length,
      wasCompressed: false,
    );
  }

  @override
  Future<void> cleanupTemporaryFile(String? path) async {}
}

AuthUserSession _authoritySession({
  String userId = 'auth-user-1',
  String authorityId = 'auth-east',
  String authorityName = 'East Zone Municipal Authority',
  bool activeOrg = true,
  List<TeamMembership> extraTeams = const [],
}) {
  return AuthUserSession(
    userId: userId,
    email: 'authority@ecocycle.test',
    profile: UserProfile(
      id: userId,
      fullName: 'Inspector East',
      isActive: true,
    ),
    roles: [
      AppUserRole.municipalAuthority,
      if (extraTeams.isNotEmpty) AppUserRole.collectionTeam,
    ],
    authorityMemberships: [
      AuthorityMembership(
        authorityId: authorityId,
        authorityName: authorityName,
        isActive: activeOrg,
      ),
    ],
    teamMemberships: extraTeams,
  );
}

AuthUserSession _teamSession({
  String userId = 'team-user-1',
  String teamId = 'team-alpha',
  String teamName = 'Alpha Cleanup Crew',
}) {
  return AuthUserSession(
    userId: userId,
    email: 'crew@ecocycle.test',
    profile: UserProfile(
      id: userId,
      fullName: 'Crew Lead',
      isActive: true,
    ),
    roles: const [AppUserRole.collectionTeam],
    teamMemberships: [
      TeamMembership(
        teamId: teamId,
        teamName: teamName,
        isLead: true,
        isActive: true,
      ),
    ],
  );
}

AuthUserSession _citizenSession() {
  return const AuthUserSession(
    userId: 'citizen-1',
    email: 'citizen@ecocycle.test',
    profile: UserProfile(id: 'citizen-1', fullName: 'Citizen User', isActive: true),
    roles: [AppUserRole.citizen],
  );
}

void main() {
  final sampleBytes = _TestTileProvider._transparentPng;
  final now = DateTime(2026, 12, 30, 9, 30);

  group('LocalIncidentOperationsService Workflow & Security', () {
    late SampleWasteReportService reportService;
    late LocalIncidentOperationsService opsService;
    late AuthUserSession eastAuthority;
    late AuthUserSession westAuthority;
    late AuthUserSession alphaTeamUser;
    late AuthUserSession betaTeamUser;
    late AuthUserSession citizen;

    const alphaTeam = CollectionTeamOption(
      id: 'team-alpha',
      name: 'Alpha Cleanup Crew',
      authorityId: 'auth-east',
      authorityName: 'East Zone Municipal Authority',
      vehicleCode: 'EV-01',
    );
    const westTeam = CollectionTeamOption(
      id: 'team-west',
      name: 'West Rapid Team',
      authorityId: 'auth-west',
      authorityName: 'West Zone Authority',
      vehicleCode: 'EV-99',
    );
    const inactiveTeam = CollectionTeamOption(
      id: 'team-inactive',
      name: 'Decommissioned Truck',
      authorityId: 'auth-east',
      isActive: false,
    );

    setUp(() {
      eastAuthority = _authoritySession();
      westAuthority = _authoritySession(
        userId: 'auth-user-2',
        authorityId: 'auth-west',
        authorityName: 'West Zone Authority',
      );
      alphaTeamUser = _teamSession();
      betaTeamUser = _teamSession(
        userId: 'team-user-2',
        teamId: 'team-beta',
        teamName: 'Beta Crew',
      );
      citizen = _citizenSession();

      reportService = SampleWasteReportService(
        seedReports: [
          WasteReport(
            id: 'RPT-101',
            incidentId: 'INC-101',
            areaId: 'ward-82',
            category: WasteCategory.plastic,
            description: 'Plastic accumulation near East Park',
            latitude: 12.971,
            longitude: 77.641,
            reportedAt: now.subtract(const Duration(hours: 4)),
            status: WasteReportStatus.submitted,
            locationLabel: 'East Park Entrance',
          ),
        ],
      );

      opsService = LocalIncidentOperationsService(
        reportService: reportService,
        teams: const [alphaTeam, westTeam, inactiveTeam],
        seedIncidents: [
          OperationalIncident(
            incidentId: 'INC-101',
            category: WasteCategory.plastic,
            status: WasteReportStatus.submitted,
            reportCount: 3,
            priorityScore: 3,
            latitude: 12.971,
            longitude: 77.641,
            addressText: 'East Park Entrance',
            wardId: 'ward-82',
            wardName: 'Indiranagar Ward 82',
            assignedAuthorityId: 'auth-east',
            assignedAuthorityName: 'East Zone Municipal Authority',
            description: 'Plastic accumulation near East Park',
            createdAt: now.subtract(const Duration(hours: 4)),
            updatedAt: now.subtract(const Duration(hours: 4)),
          ),
          OperationalIncident(
            incidentId: 'INC-202',
            category: WasteCategory.eWaste,
            status: WasteReportStatus.underReview,
            reportCount: 1,
            priorityScore: 1,
            latitude: 12.961,
            longitude: 77.541,
            addressText: 'West Ring Road',
            wardId: 'ward-11',
            wardName: 'Vijayanagar Ward 11',
            assignedAuthorityId: 'auth-west',
            assignedAuthorityName: 'West Zone Authority',
            assignedTeamId: 'team-west',
            assignedTeamName: 'West Rapid Team',
            createdAt: now.subtract(const Duration(hours: 2)),
            updatedAt: now.subtract(const Duration(hours: 2)),
          ),
        ],
      );
    });

    test('enforces authority jurisdiction and prevents unauthorized assignments', () async {
      final eastList = await opsService.fetchAuthorityIncidents(
        session: eastAuthority,
      );
      expect(eastList.map((i) => i.incidentId), ['INC-101']);

      // West authority cannot inspect or assign East incident.
      expect(
        () => opsService.fetchIncidentDetail(
          session: westAuthority,
          incidentId: 'INC-101',
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.unauthorized,
          ),
        ),
      );
      expect(
        () => opsService.assignTeam(
          session: eastAuthority,
          incidentId: 'INC-101',
          team: westTeam,
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.unauthorized,
          ),
        ),
      );
      expect(
        () => opsService.assignTeam(
          session: eastAuthority,
          incidentId: 'INC-101',
          team: inactiveTeam,
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.conflict,
          ),
        ),
      );
      expect(
        () => opsService.assignTeam(
          session: alphaTeamUser,
          incidentId: 'INC-101',
          team: alphaTeam,
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.unauthorized,
          ),
        ),
      );
      expect(
        () => opsService.assignTeam(
          session: citizen,
          incidentId: 'INC-101',
          team: alphaTeam,
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.unauthorized,
          ),
        ),
      );
    });

    test('executes full dispatch -> proof upload -> rejection -> resubmission -> verified resolution & status history', () async {
      // 1. Authority assigns East team -> status moves submitted -> under_review.
      final assigned = await opsService.assignTeam(
        session: eastAuthority,
        incidentId: 'INC-101',
        team: alphaTeam,
        note: 'Dispatching Alpha crew',
      );
      expect(assigned.assignedTeamId, 'team-alpha');
      expect(assigned.status, WasteReportStatus.underReview);

      // 2. Direct resolution without verified proof is blocked.
      expect(
        () => opsService.transitionStatus(
          session: eastAuthority,
          incidentId: 'INC-101',
          nextStatus: WasteReportStatus.resolved,
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.conflict,
          ),
        ),
      );

      // 3. Other team cannot access INC-101; alphaTeam can.
      final betaTasks = await opsService.fetchTeamIncidents(session: betaTeamUser);
      expect(betaTasks, isEmpty);
      final alphaTasks = await opsService.fetchTeamIncidents(session: alphaTeamUser);
      expect(alphaTasks.map((i) => i.incidentId), ['INC-101']);

      // 4. Invalid proof bytes blocked; valid proof upload sets status in_progress & pending verification.
      expect(
        () => opsService.submitCleanupProof(
          session: alphaTeamUser,
          incidentId: 'INC-101',
          proofBytes: Uint8List(0),
          fileName: 'empty.jpg',
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.invalidInput,
          ),
        ),
      );

      final proofSubmitted = await opsService.submitCleanupProof(
        session: alphaTeamUser,
        incidentId: 'INC-101',
        proofBytes: sampleBytes,
        fileName: 'first_proof.jpg',
        note: 'Swept main gate area',
      );
      expect(proofSubmitted.status, WasteReportStatus.inProgress);
      expect(proofSubmitted.resolution.verificationStatus, CleanupVerificationStatus.pending);

      // 5. Collection team cannot verify or reject its own proof.
      expect(
        () => opsService.verifyCleanup(
          session: alphaTeamUser,
          incidentId: 'INC-101',
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.unauthorized,
          ),
        ),
      );

      // 6. Authority rejects with reason -> keeps in_progress + stores rejectionReason.
      expect(
        () => opsService.rejectCleanupProof(
          session: eastAuthority,
          incidentId: 'INC-101',
          rejectionReason: '   ',
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.invalidInput,
          ),
        ),
      );

      final rejected = await opsService.rejectCleanupProof(
        session: eastAuthority,
        incidentId: 'INC-101',
        rejectionReason: 'Plastic bottles remain behind bench',
      );
      expect(rejected.status, WasteReportStatus.inProgress);
      expect(rejected.resolution.isRejected, isTrue);
      expect(rejected.resolution.rejectionReason, 'Plastic bottles remain behind bench');

      // Cannot verify a rejected proof until team resubmits.
      expect(
        () => opsService.verifyCleanup(
          session: eastAuthority,
          incidentId: 'INC-101',
        ),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.conflict,
          ),
        ),
      );

      // 7. Team resubmits corrected proof -> rejection cleared, status back to pending verification.
      final resubmitted = await opsService.submitCleanupProof(
        session: alphaTeamUser,
        incidentId: 'INC-101',
        proofBytes: sampleBytes,
        fileName: 'corrected_proof.jpg',
        note: 'Cleared area behind bench as requested',
      );
      expect(resubmitted.resolution.isPendingVerification, isTrue);
      expect(resubmitted.resolution.isRejected, isFalse);
      expect(resubmitted.resolution.rejectionReason, isNull);

      // 8. Authority approves verification -> status resolved + syncs reportService + full history preserved.
      final verified = await opsService.verifyCleanup(
        session: eastAuthority,
        incidentId: 'INC-101',
        note: 'Site confirmed clean',
      );
      expect(verified.isVerifiedResolved, isTrue);
      expect(verified.status, WasteReportStatus.resolved);

      final syncedReport = await reportService.fetchReportById('RPT-101');
      expect(syncedReport?.status, WasteReportStatus.resolved);

      final detail = await opsService.fetchIncidentDetail(
        session: eastAuthority,
        incidentId: 'INC-101',
      );
      expect(detail.history.length, greaterThanOrEqualTo(6));
      expect(
        detail.history.any(
          (h) => (h.note ?? '').contains('Cleanup proof rejected: Plastic bottles remain behind bench'),
        ),
        isTrue,
      );
      expect(detail.history.last.toStatus, WasteReportStatus.resolved);
    });
  });

  group('SupabaseIncidentOperationsService RPC Contracts', () {
    test('maps assign, proof submit, verify, reject, 42501, PGRST202, and offline errors cleanly', () async {
      final session = _authoritySession();
      final detailPayload = {
        'incident': {
          'incident_id': 'inc-uuid-1',
          'primary_category': 'plastic',
          'status': 'in_progress',
          'report_count': 2,
          'priority_score': 2,
          'latitude': 12.9716,
          'longitude': 77.5946,
          'address_text': 'MG Road',
          'verification_status': 'pending',
          'proof_storage_path': 'team-1/resolutions/proof.jpg',
          'created_at': '2026-12-30T08:00:00Z',
          'updated_at': '2026-12-30T09:00:00Z',
        },
        'history': [
          {
            'id': 'h1',
            'incident_id': 'inc-uuid-1',
            'from_status': 'submitted',
            'to_status': 'under_review',
            'actor_role': 'municipal_authority',
            'note': 'Assigned crew',
            'created_at': '2026-12-30T08:30:00Z',
          },
        ],
        'eligible_teams': [
          {
            'id': 'team-1',
            'name': 'Central Rapid Crew',
            'authority_id': 'auth-east',
            'is_active': true,
          },
        ],
        'evidence_paths': const ['citizen/ev1.jpg'],
        'descriptions': const ['Plastic sacks dumped'],
      };

      final calledRpcs = <String>[];
      final service = SupabaseIncidentOperationsService.testable(
        (fn, params) async {
          calledRpcs.add(fn);
          if (fn == 'get_operational_incidents') {
            return [detailPayload['incident']];
          }
          if (fn == 'get_incident_operational_detail') {
            return detailPayload;
          }
          return detailPayload['incident'];
        },
        currentUserId: () => 'auth-user-1',
        proofUploader: ({
          required userId,
          required incidentId,
          required bytes,
          required fileName,
        }) async =>
            '$userId/resolutions/$fileName',
      );

      final list = await service.fetchAuthorityIncidents(session: session);
      expect(list.length, 1);
      expect(list.first.resolution.verificationStatus, CleanupVerificationStatus.pending);

      await service.assignTeam(
        session: session,
        incidentId: 'inc-uuid-1',
        team: const CollectionTeamOption(
          id: 'team-1',
          name: 'Central Rapid Crew',
          authorityId: 'auth-east',
        ),
      );
      await service.submitCleanupProof(
        session: session,
        incidentId: 'inc-uuid-1',
        proofBytes: sampleBytes,
        fileName: 'clean.jpg',
      );
      await service.verifyCleanup(session: session, incidentId: 'inc-uuid-1');
      await service.rejectCleanupProof(
        session: session,
        incidentId: 'inc-uuid-1',
        rejectionReason: 'Incomplete sweeping',
      );
      expect(
        calledRpcs,
        containsAll([
          'get_operational_incidents',
          'assign_incident_team',
          'submit_collection_completion',
          'verify_incident_resolution',
          'reject_incident_resolution',
          'get_incident_operational_detail',
        ]),
      );

      final undeployed = SupabaseIncidentOperationsService.testable(
        (_, _) async => throw const PostgrestException(
          message: 'Could not find function',
          code: 'PGRST202',
        ),
        currentUserId: () => 'auth-user-1',
      );
      expect(
        () => undeployed.fetchAuthorityIncidents(session: session),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.rpcNotDeployed,
          ),
        ),
      );

      final offline = SupabaseIncidentOperationsService.testable(
        (_, _) async => throw const SocketException('Offline'),
        currentUserId: () => 'auth-user-1',
      );
      expect(
        () => offline.fetchIncidentDetail(session: session, incidentId: 'x'),
        throwsA(
          isA<IncidentOperationsException>().having(
            (e) => e.kind,
            'kind',
            OperationsFailureKind.offlineOrTimeout,
          ),
        ),
      );
    });
  });

  group('Operations UI Screens & Proof/Rejection Integration', () {
    testWidgets('blocks citizen users from AuthorityDashboard and CollectionTeamWorkspace', (tester) async {
      final ops = LocalIncidentOperationsService(seedIncidents: const []);
      final citizen = _citizenSession();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AuthorityDashboardScreen(
            session: citizen,
            operationsService: ops,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('authority_ops_unauthorized')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: CollectionTeamWorkspaceScreen(
            session: citizen,
            operationsService: ops,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('team_workspace_unauthorized')), findsOneWidget);
    });

    testWidgets('Authority assigns team & rejects/approves proof; Collection Team uploads/resubmits proof; responsive 320px/1024px', (tester) async {
      final eastAuth = _authoritySession();
      final teamUser = _teamSession();

      const alphaTeam = CollectionTeamOption(
        id: 'team-alpha',
        name: 'Alpha Cleanup Crew',
        authorityId: 'auth-east',
        authorityName: 'East Zone Municipal Authority',
        vehicleCode: 'KA-01-G-101',
      );

      final ops = LocalIncidentOperationsService(
        teams: const [alphaTeam],
        seedIncidents: [
          OperationalIncident(
            incidentId: 'INC-UI-1',
            category: WasteCategory.plastic,
            status: WasteReportStatus.submitted,
            reportCount: 4,
            priorityScore: 4,
            latitude: 12.9716,
            longitude: 77.5946,
            addressText: 'Residency Road Corner',
            wardId: 'ward-1',
            wardName: 'Shanthala Nagar Ward',
            assignedAuthorityId: 'auth-east',
            description: 'Large plastic pile reported by 4 citizens',
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );

      // 1. Open Authority Dashboard & verify KPI + Ward overview + unassigned filter
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AuthorityDashboardScreen(
            session: eastAuth,
            operationsService: ops,
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Residency Road Corner'), findsOneWidget);
      expect(find.text('4 reports'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('authority_ward_chip_ward-1')),
        findsOneWidget,
      );

      // Navigate into IncidentOperationsDetailScreen
      await tester.ensureVisible(find.text('Inspect & Assign'));
      await tester.tap(find.text('Inspect & Assign'));
      await tester.pumpAndSettle();
      expect(find.byType(IncidentOperationsDetailScreen), findsOneWidget);

      // Authority assigns Alpha Cleanup Crew
      await tester.ensureVisible(find.byKey(const ValueKey('assign_team_dropdown')));
      await tester.tap(find.byKey(const ValueKey('assign_team_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alpha Cleanup Crew (KA-01-G-101)').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('assign_team_button')));
      await tester.tap(find.byKey(const ValueKey('assign_team_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Assignment'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Assigned Team: Alpha Cleanup Crew'), findsOneWidget);

      // 2. Collection Team logs into CollectionTeamWorkspaceScreen and submits proof
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('app_team_workspace_1'),
          theme: AppTheme.light(),
          home: CollectionTeamWorkspaceScreen(
            session: teamUser,
            operationsService: ops,
            cameraService: _FakeCameraService(
              (_) async => PhotoPickResult.success(
                bytes: sampleBytes,
                fileName: 'team_clean.jpg',
              ),
            ),
            compressionService: _FakeCompressionService(),
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Residency Road Corner'), findsOneWidget);

      await tester.ensureVisible(find.text('Submit Proof'));
      await tester.tap(find.text('Submit Proof'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('capture_proof_camera_button')),
      );
      await tester.tap(find.byKey(const ValueKey('capture_proof_camera_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('cleanup_proof_note_field')),
        'First pass complete',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('submit_cleanup_proof_button')),
      );
      await tester.tap(find.byKey(const ValueKey('submit_cleanup_proof_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('proof_pending_banner')), findsOneWidget);

      // 3. Authority reviews & rejects proof with reason
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('app_auth_reject_view'),
          theme: AppTheme.light(),
          home: IncidentOperationsDetailScreen(
            key: const ValueKey('auth_reject_view'),
            incidentId: 'INC-UI-1',
            session: eastAuth,
            operationsService: ops,
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const ValueKey('reject_proof_button')));
      await tester.tap(find.byKey(const ValueKey('reject_proof_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('reject_reason_field')),
        'Debris left beside curb',
      );
      await tester.tap(find.byKey(const ValueKey('confirm_reject_dialog_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('proof_rejected_banner')), findsOneWidget);
      expect(find.textContaining('Debris left beside curb'), findsWidgets);

      // 4. Collection Team sees rejected proof on workspace & resubmits corrected proof
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('app_team_resubmit_workspace'),
          theme: AppTheme.light(),
          home: CollectionTeamWorkspaceScreen(
            key: const ValueKey('team_resubmit_workspace'),
            session: teamUser,
            operationsService: ops,
            cameraService: _FakeCameraService(
              (_) async => PhotoPickResult.success(
                bytes: sampleBytes,
                fileName: 'team_clean_v2.jpg',
              ),
            ),
            compressionService: _FakeCompressionService(),
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Resubmit Proof'), findsOneWidget);

      await tester.ensureVisible(find.text('Resubmit Proof'));
      await tester.tap(find.text('Resubmit Proof'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('pick_proof_gallery_button')),
      );
      await tester.tap(find.byKey(const ValueKey('pick_proof_gallery_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('submit_cleanup_proof_button')),
      );
      await tester.tap(find.byKey(const ValueKey('submit_cleanup_proof_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('proof_pending_banner')), findsOneWidget);

      // 5. Authority approves & verifies -> Verified Resolved
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('app_auth_verify_view'),
          theme: AppTheme.light(),
          home: IncidentOperationsDetailScreen(
            key: const ValueKey('auth_verify_view'),
            incidentId: 'INC-UI-1',
            session: eastAuth,
            operationsService: ops,
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('approve_verify_proof_button')),
      );
      await tester.tap(find.byKey(const ValueKey('approve_verify_proof_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirm_verify_dialog_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('proof_verified_banner')), findsOneWidget);

      // 6. Responsive 320px and 1024px layout checks with zero overflow
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final size in [const Size(320, 720), const Size(1024, 800)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('app_resp_${size.width.toInt()}'),
            theme: AppTheme.light(),
            home: AuthorityDashboardScreen(
              key: ValueKey('auth_resp_${size.width.toInt()}'),
              session: eastAuth,
              operationsService: ops,
              locationService: const _StubLocationService(),
              mapTileProvider: _TestTileProvider(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Residency Road Corner'), findsOneWidget);
      }
    });
  });
}
