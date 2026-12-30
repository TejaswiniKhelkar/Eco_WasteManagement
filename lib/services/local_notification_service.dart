import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/auth_models.dart';
import '../models/notification_models.dart';
import '../models/waste_report.dart';
import 'notification_service.dart';

/// Deterministic local/demo implementation of [NotificationService] supporting
/// per-user isolation, duplicate prevention by `dedupeKey`, read/unread state,
/// and live in-memory [incidentUpdates] synchronization when Supabase is
/// not configured.
class LocalNotificationService implements NotificationService {
  LocalNotificationService({
    List<AppNotification>? seedNotifications,
    this.pushGateway = const UnconfiguredPushNotificationGateway(),
  }) {
    if (seedNotifications != null) {
      for (final item in seedNotifications) {
        _storeNotification(item);
      }
    }
  }

  final PushNotificationGateway pushGateway;
  final Map<String, List<AppNotification>> _byUser = {};
  final ValueNotifier<List<AppNotification>> _notifications =
      ValueNotifier<List<AppNotification>>(const []);
  final ValueNotifier<int> _unreadCount = ValueNotifier<int>(0);
  final ValueNotifier<RealtimeConnectionState> _realtimeState =
      ValueNotifier<RealtimeConnectionState>(
    RealtimeConnectionState.disconnected,
  );
  final StreamController<IncidentRealtimeEvent> _incidentStream =
      StreamController<IncidentRealtimeEvent>.broadcast();

  AuthUserSession? _activeSession;
  int _seq = 1;

  @override
  ValueListenable<List<AppNotification>> get notifications => _notifications;

  @override
  ValueListenable<int> get unreadCount => _unreadCount;

  @override
  ValueListenable<RealtimeConnectionState> get realtimeState =>
      _realtimeState;

  @override
  Stream<IncidentRealtimeEvent> get incidentUpdates => _incidentStream.stream;

  @override
  Future<void> initializeForSession(AuthUserSession? session) async {
    if (session == null || session.resolveAuthorizationError() != null) {
      _activeSession = null;
      _realtimeState.value = RealtimeConnectionState.disconnected;
      _notifications.value = const [];
      _unreadCount.value = 0;
      await pushGateway.unregisterSession();
      return;
    }

    _activeSession = session;
    _realtimeState.value = RealtimeConnectionState.localOnly;
    await pushGateway.syncSessionToken(session);
    _syncPublishedList();
  }

  @override
  Future<List<AppNotification>> fetchNotifications({int limit = 60}) async {
    final session = _activeSession;
    if (session == null || session.resolveAuthorizationError() != null) {
      throw const NotificationServiceException(
        message: 'Sign in with an active profile to view notifications.',
        isUnauthorized: true,
      );
    }
    _syncPublishedList();
    final items = _notifications.value;
    if (items.length <= limit) return items;
    return List<AppNotification>.unmodifiable(items.sublist(0, limit));
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    final session = _activeSession;
    if (session == null) {
      throw const NotificationServiceException(
        message: 'Authentication required.',
        isUnauthorized: true,
      );
    }
    final list = _byUser[session.userId];
    if (list == null) return;
    final idx = list.indexWhere((n) => n.id == notificationId);
    if (idx == -1 || list[idx].isRead) return;
    list[idx] = list[idx].copyWith(isRead: true, readAt: DateTime.now());
    _syncPublishedList();
  }

  @override
  Future<void> markAllAsRead() async {
    final session = _activeSession;
    if (session == null) {
      throw const NotificationServiceException(
        message: 'Authentication required.',
        isUnauthorized: true,
      );
    }
    final list = _byUser[session.userId];
    if (list == null) return;
    final now = DateTime.now();
    for (var i = 0; i < list.length; i++) {
      if (!list[i].isRead) {
        list[i] = list[i].copyWith(isRead: true, readAt: now);
      }
    }
    _syncPublishedList();
  }

  /// Appends a role-scoped notification for [recipientUserId] while preventing
  /// duplicate notifications matching `(recipientUserId, dedupeKey)`.
  AppNotification? recordNotification({
    required String recipientUserId,
    required AppUserRole recipientRole,
    required String eventKey,
    required String dedupeKey,
    required AppNotificationCategory category,
    required String title,
    required String body,
    String? incidentId,
    String? reportId,
    Map<String, dynamic> metadata = const <String, dynamic>{},
    DateTime? createdAt,
  }) {
    final created = AppNotification(
      id: 'notif-${_seq++}',
      recipientUserId: recipientUserId,
      recipientRole: recipientRole,
      eventKey: eventKey,
      dedupeKey: dedupeKey,
      category: category,
      title: title,
      body: body,
      createdAt: createdAt ?? DateTime.now(),
      incidentId: incidentId,
      reportId: reportId,
      metadata: metadata,
    );
    final added = _storeNotification(created);
    if (!added) return null;
    if (_activeSession?.userId == recipientUserId) {
      _syncPublishedList();
    }
    return created;
  }

  /// Publishes a live incident sync event to open screens/queues.
  void emitIncidentUpdate({
    required String table,
    required String eventType,
    String? incidentId,
    String? reportId,
  }) {
    if (_activeSession == null || _incidentStream.isClosed) return;
    _incidentStream.add(
      IncidentRealtimeEvent(
        table: table,
        eventType: eventType,
        receivedAt: DateTime.now(),
        incidentId: incidentId,
        reportId: reportId,
      ),
    );
  }

  /// Records role-specific notifications for report status updates.
  void notifyStatusProgression({
    required String incidentId,
    required WasteReportStatus toStatus,
    required String locationLabel,
    String? reportId,
    String? citizenUserId,
    String? teamMemberUserId,
  }) {
    if (citizenUserId != null) {
      final (title, body, cat) = switch (toStatus) {
        WasteReportStatus.submitted => (
            'Waste Report Submitted',
            'Your report at $locationLabel has been queued for review.',
            AppNotificationCategory.reportUpdate,
          ),
        WasteReportStatus.underReview => (
            'Complaint Under Review',
            'Your complaint at $locationLabel is under authority review.',
            AppNotificationCategory.reportUpdate,
          ),
        WasteReportStatus.inProgress => (
            'Collection Work Started',
            'Cleanup work is in progress at $locationLabel.',
            AppNotificationCategory.reportUpdate,
          ),
        WasteReportStatus.resolved => (
            'Complaint Verified & Resolved',
            'Cleanup at $locationLabel was verified and resolved.',
            AppNotificationCategory.resolution,
          ),
      };
      recordNotification(
        recipientUserId: citizenUserId,
        recipientRole: AppUserRole.citizen,
        eventKey: 'incident_status_${toStatus.apiKey}',
        dedupeKey: 'citizen_status:$incidentId:${toStatus.apiKey}',
        category: cat,
        title: title,
        body: body,
        incidentId: incidentId,
        reportId: reportId,
      );
    }

    if (toStatus == WasteReportStatus.resolved && teamMemberUserId != null) {
      recordNotification(
        recipientUserId: teamMemberUserId,
        recipientRole: AppUserRole.collectionTeam,
        eventKey: 'cleanup_verified',
        dedupeKey: 'team_verified:$incidentId',
        category: AppNotificationCategory.resolution,
        title: 'Cleanup Verification Completed',
        body: 'Authority verified cleanup completion for $locationLabel.',
        incidentId: incidentId,
      );
    }
    emitIncidentUpdate(
      table: 'waste_incidents',
      eventType: 'update',
      incidentId: incidentId,
      reportId: reportId,
    );
  }

  bool _storeNotification(AppNotification item) {
    final list = _byUser.putIfAbsent(item.recipientUserId, () => []);
    final exists = list.any(
      (n) => n.id == item.id || n.dedupeKey == item.dedupeKey,
    );
    if (exists) return false;
    list.insert(0, item);
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return true;
  }

  void _syncPublishedList() {
    final uid = _activeSession?.userId;
    if (uid == null) {
      _notifications.value = const [];
      _unreadCount.value = 0;
      return;
    }
    final items = List<AppNotification>.unmodifiable(_byUser[uid] ?? const []);
    _notifications.value = items;
    _unreadCount.value = items.where((n) => !n.isRead).length;
  }

  @override
  Future<void> disposeService() async {
    _activeSession = null;
    _realtimeState.value = RealtimeConnectionState.disconnected;
    _notifications.value = const [];
    _unreadCount.value = 0;
    if (!_incidentStream.isClosed) {
      await _incidentStream.close();
    }
    _notifications.dispose();
    _unreadCount.dispose();
    _realtimeState.dispose();
  }
}
