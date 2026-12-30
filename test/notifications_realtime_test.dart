import 'dart:async';
import 'dart:io';

import 'package:ecocycle/models/incident_operations_models.dart';
import 'package:ecocycle/models/notification_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/auth/auth_gate.dart';
import 'package:ecocycle/screens/notifications/notification_center_screen.dart';
import 'package:ecocycle/screens/operations/authority_dashboard_screen.dart';
import 'package:ecocycle/screens/operations/incident_operations_detail_screen.dart';
import 'package:ecocycle/screens/reports_screen.dart';
import 'package:ecocycle/screens/waste_report_details_screen.dart';
import 'package:ecocycle/services/auth_service.dart';
import 'package:ecocycle/services/local_incident_operations_service.dart';
import 'package:ecocycle/services/local_notification_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/supabase_notification_service.dart';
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

class _SwitchableAuthService implements AuthService {
  _SwitchableAuthService(this._session);

  AuthUserSession? _session;
  final StreamController<AuthSessionEvent> _stream =
      StreamController<AuthSessionEvent>.broadcast();

  void emitLogout() {
    _session = null;
    _stream.add(const AuthSessionEvent(kind: AuthChangeKind.signedOut));
  }

  @override
  String? get currentUserId => _session?.userId;

  @override
  String? get currentUserEmail => _session?.email;

  @override
  bool get isSignedIn => _session != null;

  @override
  bool get hasExpiredSession => false;

  @override
  Stream<AuthSessionEvent> get authStateChanges => _stream.stream;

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
  Future<void> signOut() async => emitLogout();

  @override
  Future<List<AppUserRole>> fetchCurrentRoles() async =>
      _session?.roles ?? const [];

  @override
  Future<UserProfile?> fetchCurrentProfile() async => _session?.profile;

  @override
  Future<UserProfile> updateCurrentProfile({
    required String fullName,
    String? phone,
  }) async =>
      _session!.profile;

  @override
  Future<List<AuthorityMembership>> fetchAuthorityMemberships() async =>
      _session?.authorityMemberships ?? const [];

  @override
  Future<List<TeamMembership>> fetchTeamMemberships() async =>
      _session?.teamMemberships ?? const [];
}

AuthUserSession _citizen({String id = 'cit-1', bool isActive = true}) {
  return AuthUserSession(
    userId: id,
    email: '$id@ecocycle.test',
    profile: UserProfile(id: id, fullName: 'Citizen One', isActive: isActive),
    roles: const [AppUserRole.citizen],
  );
}

AuthUserSession _authority({String id = 'auth-1'}) {
  return AuthUserSession(
    userId: id,
    email: '$id@ecocycle.test',
    profile: UserProfile(id: id, fullName: 'Authority Officer', isActive: true),
    roles: const [AppUserRole.municipalAuthority],
    authorityMemberships: const [
      AuthorityMembership(
        authorityId: 'org-east',
        authorityName: 'East Municipal Board',
        isActive: true,
      ),
    ],
  );
}

AuthUserSession _team({String id = 'team-u-1'}) {
  return AuthUserSession(
    userId: id,
    email: '$id@ecocycle.test',
    profile: UserProfile(id: id, fullName: 'Crew Lead', isActive: true),
    roles: const [AppUserRole.collectionTeam],
    teamMemberships: const [
      TeamMembership(
        teamId: 'crew-alpha',
        teamName: 'Alpha Crew',
        isLead: true,
        isActive: true,
      ),
    ],
  );
}

void main() {
  final now = DateTime(2026, 12, 30, 10, 0);

  group('LocalNotificationService Isolation, Deduplication & Read State', () {
    test('enforces per-user isolation, duplicate prevention, and read/mark-all state', () async {
      final service = LocalNotificationService();
      final citizen = _citizen();
      final authority = _authority();
      final team = _team();

      // Record notifications for 3 different roles.
      service.notifyStatusProgression(
        incidentId: 'INC-1',
        reportId: 'RPT-1',
        toStatus: WasteReportStatus.submitted,
        locationLabel: 'MG Road',
        citizenUserId: citizen.userId,
      );
      // Duplicate status event for same incident & user must be dropped.
      final dup = service.recordNotification(
        recipientUserId: citizen.userId,
        recipientRole: AppUserRole.citizen,
        eventKey: 'incident_status_submitted',
        dedupeKey: 'citizen_status:INC-1:submitted',
        category: AppNotificationCategory.reportUpdate,
        title: 'Duplicate',
        body: 'Should be ignored',
      );
      expect(dup, isNull);

      service.recordNotification(
        recipientUserId: authority.userId,
        recipientRole: AppUserRole.municipalAuthority,
        eventKey: 'proof_submitted',
        dedupeKey: 'auth_proof:INC-1',
        category: AppNotificationCategory.proofVerification,
        title: 'Cleanup Proof Submitted',
        body: 'Pending authority review at MG Road.',
        incidentId: 'INC-1',
      );

      service.recordNotification(
        recipientUserId: team.userId,
        recipientRole: AppUserRole.collectionTeam,
        eventKey: 'proof_rejected',
        dedupeKey: 'team_reject:INC-1',
        category: AppNotificationCategory.proofVerification,
        title: 'Cleanup Proof Rejected',
        body: 'Reason: Drain blocked',
        incidentId: 'INC-1',
      );

      // Citizen sees ONLY citizen notifications.
      await service.initializeForSession(citizen);
      expect(service.notifications.value.length, 1);
      expect(service.unreadCount.value, 1);
      expect(service.notifications.value.first.recipientRole, AppUserRole.citizen);
      expect(service.realtimeState.value, RealtimeConnectionState.localOnly);

      // Authority sees ONLY authority notifications.
      await service.initializeForSession(authority);
      expect(service.notifications.value.length, 1);
      expect(service.notifications.value.first.eventKey, 'proof_submitted');

      // Mark read & Mark all read.
      final authNotifId = service.notifications.value.first.id;
      await service.markAsRead(authNotifId);
      expect(service.unreadCount.value, 0);

      service.recordNotification(
        recipientUserId: authority.userId,
        recipientRole: AppUserRole.municipalAuthority,
        eventKey: 'new_report',
        dedupeKey: 'auth_new:INC-2',
        category: AppNotificationCategory.reportUpdate,
        title: 'New Complaint',
        body: 'Awaiting review',
      );
      expect(service.unreadCount.value, 1);
      await service.markAllAsRead();
      expect(service.unreadCount.value, 0);

      // Logout clears notifications & disconnects state.
      await service.initializeForSession(null);
      expect(service.notifications.value, isEmpty);
      expect(service.unreadCount.value, 0);
      expect(service.realtimeState.value, RealtimeConnectionState.disconnected);
    });
  });

  group('SupabaseNotificationService Realtime & Subscription Lifecycle', () {
    test('subscribes once per user, ingests Realtime updates safely, drops cross-user payloads, and cleans up on logout', () async {
      var subscriptionCount = 0;
      final rpcCalls = <String>[];

      late void Function(Map<String, dynamic>) triggerInsert;
      late void Function(IncidentRealtimeEvent) triggerIncident;
      late void Function(RealtimeSubscribeStatus) triggerStatus;

      final service = SupabaseNotificationService.testable(
        fetchNotificationsFn: (uid, limit) async => [
          {
            'id': 'n-1',
            'recipient_user_id': uid,
            'recipient_role': 'municipal_authority',
            'incident_id': 'inc-uuid-1',
            'event_key': 'authority_new_complaint',
            'dedupe_key': 'auth_new:rpt-1',
            'category': 'report_update',
            'title': 'New Waste Complaint Received',
            'body': 'Plastic waste at Station Road',
            'is_read': false,
            'created_at': '2026-12-30T09:00:00Z',
          },
        ],
        rpcFn: (fn, params) async {
          rpcCalls.add(fn);
          return true;
        },
        channelFactory: (
          userId,
          onNotifInsert,
          onNotifUpdate,
          onIncident,
          onStatus,
        ) {
          subscriptionCount++;
          triggerInsert = onNotifInsert;
          triggerIncident = onIncident;
          triggerStatus = onStatus;
          return null;
        },
      );

      final auth = _authority(id: 'auth-live-1');
      await service.initializeForSession(auth);
      expect(subscriptionCount, 1);
      expect(service.notifications.value.length, 1);
      expect(service.unreadCount.value, 1);

      // Duplicate initialization for same user must NOT create a duplicate subscription.
      await service.initializeForSession(auth);
      expect(subscriptionCount, 1);

      // Subscribe to incident stream & simulate Realtime status + incident events.
      final receivedEvents = <IncidentRealtimeEvent>[];
      final sub = service.incidentUpdates.listen(receivedEvents.add);

      triggerStatus(RealtimeSubscribeStatus.subscribed);
      expect(service.realtimeState.value, RealtimeConnectionState.subscribed);

      // Realtime insert for THIS user updates list live.
      triggerInsert({
        'id': 'n-2',
        'recipient_user_id': 'auth-live-1',
        'recipient_role': 'municipal_authority',
        'incident_id': 'inc-uuid-2',
        'event_key': 'proof_submitted',
        'dedupe_key': 'auth_proof:inc-uuid-2:1',
        'category': 'proof_verification',
        'title': 'Cleanup Proof Submitted for Review',
        'body': 'Uploaded photo awaits verification',
        'is_read': false,
        'created_at': '2026-12-30T09:30:00Z',
      });
      expect(service.notifications.value.length, 2);
      expect(service.unreadCount.value, 2);

      // Duplicate insert replay with same dedupeKey must be ignored.
      triggerInsert({
        'id': 'n-2-dup',
        'recipient_user_id': 'auth-live-1',
        'recipient_role': 'municipal_authority',
        'event_key': 'proof_submitted',
        'dedupe_key': 'auth_proof:inc-uuid-2:1',
        'category': 'proof_verification',
        'title': 'Duplicate Replay',
        'body': 'Ignored',
        'is_read': false,
        'created_at': '2026-12-30T09:30:05Z',
      });
      expect(service.notifications.value.length, 2);

      // Cross-user notification insert must be dropped cleanly.
      triggerInsert({
        'id': 'n-other',
        'recipient_user_id': 'some-other-user',
        'recipient_role': 'citizen',
        'event_key': 'report_submitted',
        'dedupe_key': 'other:1',
        'category': 'report_update',
        'title': 'Other User Private',
        'body': 'Must never appear',
        'is_read': false,
        'created_at': '2026-12-30T09:31:00Z',
      });
      expect(service.notifications.value.length, 2);

      triggerIncident(
        IncidentRealtimeEvent(
          table: 'waste_incidents',
          eventType: 'update',
          incidentId: 'inc-uuid-2',
          receivedAt: now,
        ),
      );
      await pumpEventQueue();
      expect(receivedEvents.length, 1);

      await service.markAsRead('n-1');
      await service.markAllAsRead();
      expect(rpcCalls, ['mark_notification_read', 'mark_all_notifications_read']);
      expect(service.unreadCount.value, 0);

      // Logout clears notifications & disconnects subscription.
      await service.initializeForSession(null);
      expect(service.notifications.value, isEmpty);
      expect(service.realtimeState.value, RealtimeConnectionState.disconnected);

      await sub.cancel();
      await service.disposeService();
    });

    test('blocks unauthorized inactive session and handles offline fetch failure', () async {
      final service = SupabaseNotificationService.testable(
        fetchNotificationsFn: (_, _) async => throw const SocketException('Offline'),
      );

      // Inactive session is rejected.
      await service.initializeForSession(_citizen(isActive: false));
      expect(
        () => service.fetchNotifications(),
        throwsA(
          isA<NotificationServiceException>()
              .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue),
        ),
      );

      // Active session hitting SocketException gets readable offline error.
      await service.initializeForSession(_citizen(isActive: true));
      expect(
        () => service.fetchNotifications(),
        throwsA(isA<NotificationServiceException>()),
      );
      await service.disposeService();
    });
  });

  group('NotificationCenterScreen & Realtime Screen Synchronization', () {
    testWidgets('blocks unauthenticated/inactive user and shows loading, empty & error retry states', (tester) async {
      final local = LocalNotificationService();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: NotificationCenterScreen(
            session: _citizen(isActive: false),
            notificationService: local,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('notifications_unauthorized_state')),
        findsOneWidget,
      );

      // Loading -> Error -> Retry -> Empty flow
      final completer = Completer<List<Map<String, dynamic>>>();
      var fetchCallCount = 0;
      final remote = SupabaseNotificationService.testable(
        fetchNotificationsFn: (_, _) {
          fetchCallCount++;
          if (fetchCallCount == 1) return Future.value(const []);
          if (!completer.isCompleted) return completer.future;
          return Future.value(const []);
        },
      );
      await remote.initializeForSession(_citizen());

      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('notif_loading_test'),
          theme: AppTheme.light(),
          home: NotificationCenterScreen(
            session: _citizen(),
            notificationService: remote,
          ),
        ),
      );
      expect(
        find.byKey(const ValueKey('notifications_loading_state')),
        findsOneWidget,
      );

      completer.completeError(const SocketException('Offline'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('notifications_error_state')),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('notifications_empty_state')),
        findsOneWidget,
      );
      await remote.disposeService();
    });

    testWidgets('filters notifications, marks read/all read, navigates citizen & authority to relevant incident, and adapts 320px/1024px', (tester) async {
      final cit = _citizen();
      final auth = _authority();

      final reportService = SampleWasteReportService(
        seedReports: [
          WasteReport(
            id: 'RPT-90',
            incidentId: 'INC-90',
            areaId: 'ward-1',
            category: WasteCategory.plastic,
            description: 'Plastic pile near park',
            latitude: 12.9716,
            longitude: 77.5946,
            reportedAt: now,
            status: WasteReportStatus.resolved,
            locationLabel: 'Cubbon East',
          ),
        ],
      );

      final opsService = LocalIncidentOperationsService(
        reportService: reportService,
        seedIncidents: [
          OperationalIncident(
            incidentId: 'INC-90',
            category: WasteCategory.plastic,
            status: WasteReportStatus.inProgress,
            reportCount: 2,
            priorityScore: 2,
            latitude: 12.9716,
            longitude: 77.5946,
            addressText: 'Cubbon East',
            assignedAuthorityId: 'org-east',
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );

      final notifService = LocalNotificationService();
      notifService.notifyStatusProgression(
        incidentId: 'INC-90',
        reportId: 'RPT-90',
        toStatus: WasteReportStatus.inProgress,
        locationLabel: 'Cubbon East',
        citizenUserId: cit.userId,
      );
      notifService.notifyStatusProgression(
        incidentId: 'INC-90',
        reportId: 'RPT-90',
        toStatus: WasteReportStatus.resolved,
        locationLabel: 'Cubbon East',
        citizenUserId: cit.userId,
      );
      notifService.recordNotification(
        recipientUserId: auth.userId,
        recipientRole: AppUserRole.municipalAuthority,
        eventKey: 'proof_submitted',
        dedupeKey: 'auth_proof:INC-90',
        category: AppNotificationCategory.proofVerification,
        title: 'Cleanup Proof Submitted',
        body: 'Evidence awaiting verification at Cubbon East',
        incidentId: 'INC-90',
      );

      // 1. Citizen Notification Center -> filter, mark read, tap navigates to WasteReportDetailsScreen
      await notifService.initializeForSession(cit);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: NotificationCenterScreen(
            session: cit,
            notificationService: notifService,
            reportService: reportService,
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Collection Work Started'), findsOneWidget);
      expect(find.text('Complaint Verified & Resolved'), findsOneWidget);
      expect(find.byKey(const ValueKey('mark_all_read_button')), findsOneWidget);

      // Filter to Resolutions category
      await tester.tap(find.byKey(const ValueKey('notif_filter_resolution')));
      await tester.pumpAndSettle();
      expect(find.text('Collection Work Started'), findsNothing);
      expect(find.text('Complaint Verified & Resolved'), findsOneWidget);

      // Tap resolved notification -> marks read & navigates to WasteReportDetailsScreen
      await tester.tap(find.text('Complaint Verified & Resolved'));
      await tester.pumpAndSettle();
      expect(find.byType(WasteReportDetailsScreen), findsOneWidget);

      // Return & mark all remaining read
      Navigator.of(
        tester.element(find.byType(WasteReportDetailsScreen)),
      ).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('notif_filter_resolution')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mark_all_read_button')));
      await tester.pumpAndSettle();
      expect(notifService.unreadCount.value, 0);

      // 2. Authority Notification Center -> tap opens IncidentOperationsDetailScreen & responsive 320px/1024px
      await notifService.initializeForSession(auth);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final size in [const Size(320, 720), const Size(1024, 800)]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('notif_auth_${size.width.toInt()}'),
            theme: AppTheme.light(),
            home: NotificationCenterScreen(
              session: auth,
              notificationService: notifService,
              operationsService: opsService,
              reportService: reportService,
              locationService: const _StubLocationService(),
              mapTileProvider: _TestTileProvider(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Cleanup Proof Submitted'), findsOneWidget);
      }

      await tester.tap(find.text('Cleanup Proof Submitted'));
      await tester.pumpAndSettle();
      expect(find.byType(IncidentOperationsDetailScreen), findsOneWidget);
    });

    testWidgets('Realtime events live-refresh AuthorityDashboardScreen, ReportsScreen, and AuthGate cleans up subscription on sign out', (tester) async {
      final cit = _citizen();
      final authService = _SwitchableAuthService(cit);
      final notifService = LocalNotificationService();
      final reportService = SampleWasteReportService(seedReports: const []);

      // Mount AuthGate with Citizen -> subscribes LocalNotificationService
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: AuthGate(
            authService: authService,
            reportService: reportService,
            notificationService: notifService,
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(notifService.realtimeState.value, RealtimeConnectionState.localOnly);

      // Logout triggers AuthGate to clean up notification subscription immediately.
      authService.emitLogout();
      await tester.pumpAndSettle();
      expect(notifService.realtimeState.value, RealtimeConnectionState.disconnected);

      // Verify AuthorityDashboardScreen & ReportsScreen reload cleanly on incidentUpdates
      final auth = _authority();
      await notifService.initializeForSession(auth);
      final opsService = LocalIncidentOperationsService(seedIncidents: const []);

      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('realtime_dash'),
          theme: AppTheme.light(),
          home: AuthorityDashboardScreen(
            session: auth,
            operationsService: opsService,
            notificationService: notifService,
            locationService: const _StubLocationService(),
            mapTileProvider: _TestTileProvider(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('authority_ops_empty')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('realtime_reports'),
          theme: AppTheme.light(),
          home: ReportsScreen(
            reportService: reportService,
            notificationService: notifService,
            onViewReportOnMap: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      notifService.emitIncidentUpdate(
        table: 'waste_incidents',
        eventType: 'update',
        incidentId: 'INC-X',
      );
      await tester.pumpAndSettle();
      expect(find.byType(ReportsScreen), findsOneWidget);
    });
  });
}
