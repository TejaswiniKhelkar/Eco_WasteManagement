import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/auth_models.dart';
import '../models/notification_models.dart';
import 'notification_service.dart';

typedef NotificationsFetchFn = Future<List<Map<String, dynamic>>> Function(
  String userId,
  int limit,
);
typedef NotificationRpcFn = Future<dynamic> Function(
  String fn,
  Map<String, dynamic> params,
);
typedef RealtimeChannelFactory = RealtimeChannel? Function(
  String userId,
  void Function(Map<String, dynamic> payload) onNotificationInsert,
  void Function(Map<String, dynamic> payload) onNotificationUpdate,
  void Function(IncidentRealtimeEvent event) onIncidentUpdate,
  void Function(RealtimeSubscribeStatus status) onStatus,
);

/// Supabase-backed Notification Center + Realtime subscription manager.
///
/// Subscribes only for authorized active users, prevents duplicate channels,
/// deduplicates notifications by `id` / `dedupeKey`, and cleans up subscriptions
/// immediately on logout or dispose.
class SupabaseNotificationService implements NotificationService {
  SupabaseNotificationService({
    required SupabaseClient this.client,
    this.pushGateway = const UnconfiguredPushNotificationGateway(),
    this.requestTimeout = const Duration(seconds: 12),
  })  : _fetchFn = null,
        rpcFn = null,
        channelFactory = null;

  @visibleForTesting
  SupabaseNotificationService.testable({
    NotificationsFetchFn? fetchNotificationsFn,
    this.rpcFn,
    this.channelFactory,
    this.pushGateway = const UnconfiguredPushNotificationGateway(),
    this.requestTimeout = const Duration(seconds: 12),
  })  : client = null,
        _fetchFn = fetchNotificationsFn;

  final SupabaseClient? client;
  final NotificationsFetchFn? _fetchFn;
  final NotificationRpcFn? rpcFn;
  final RealtimeChannelFactory? channelFactory;
  final PushNotificationGateway pushGateway;
  final Duration requestTimeout;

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
  RealtimeChannel? _channel;
  VoidCallback? _testUnsubscribeCallback;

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
      await _teardownChannelAndClear();
      return;
    }

    // Prevent duplicate subscription when session user hasn't changed.
    if (_activeSession?.userId == session.userId &&
        (_channel != null || _testUnsubscribeCallback != null)) {
      _activeSession = session;
      return;
    }

    await _teardownChannelAndClear();
    _activeSession = session;
    await pushGateway.syncSessionToken(session);

    _startRealtimeSubscription(session);
    try {
      await fetchNotifications();
    } catch (_) {
      // Preserve live subscription even if initial list fetch hits offline error;
      // callers/UI inspect fetchNotifications error explicitly when opened.
    }
  }

  void _startRealtimeSubscription(AuthUserSession session) {
    _realtimeState.value = RealtimeConnectionState.connecting;

    final customFactory = channelFactory;
    if (customFactory != null) {
      final ch = customFactory(
        session.userId,
        ingestNotificationInsert,
        ingestNotificationUpdate,
        ingestIncidentEvent,
        _handleSubscribeStatus,
      );
      _channel = ch;
      if (ch == null) {
        _realtimeState.value = RealtimeConnectionState.subscribed;
        _testUnsubscribeCallback = () {
          _realtimeState.value = RealtimeConnectionState.disconnected;
        };
      }
      return;
    }

    final supabase = client;
    if (supabase == null) return;

    final channel = supabase.channel('ecocycle_ops_${session.userId}');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_user_id',
            value: session.userId,
          ),
          callback: (payload) => ingestNotificationInsert(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'recipient_user_id',
            value: session.userId,
          ),
          callback: (payload) => ingestNotificationUpdate(payload.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'waste_incidents',
          callback: (payload) => ingestIncidentEvent(
            IncidentRealtimeEvent(
              table: 'waste_incidents',
              eventType: payload.eventType.name,
              receivedAt: DateTime.now(),
              incidentId: (payload.newRecord['id'] ??
                  payload.oldRecord['id']) as String?,
            ),
          ),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'report_resolutions',
          callback: (payload) => ingestIncidentEvent(
            IncidentRealtimeEvent(
              table: 'report_resolutions',
              eventType: payload.eventType.name,
              receivedAt: DateTime.now(),
              incidentId: (payload.newRecord['incident_id'] ??
                  payload.oldRecord['incident_id']) as String?,
            ),
          ),
        )
        .subscribe((status, [error]) {
          _handleSubscribeStatus(status);
        });

    _channel = channel;
  }

  void _handleSubscribeStatus(RealtimeSubscribeStatus status) {
    _realtimeState.value = switch (status) {
      RealtimeSubscribeStatus.subscribed => RealtimeConnectionState.subscribed,
      RealtimeSubscribeStatus.closed => RealtimeConnectionState.disconnected,
      RealtimeSubscribeStatus.channelError ||
      RealtimeSubscribeStatus.timedOut =>
        RealtimeConnectionState.error,
    };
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

    try {
      final safeLimit = limit.clamp(1, 150);
      final List<Map<String, dynamic>> rows;
      if (_fetchFn != null) {
        rows = await _fetchFn(session.userId, safeLimit).timeout(requestTimeout);
      } else {
        final raw = await client!
            .from('notifications')
            .select()
            .eq('recipient_user_id', session.userId)
            .order('created_at', ascending: false)
            .limit(safeLimit)
            .timeout(requestTimeout);
        rows = (raw as List<dynamic>).whereType<Map<String, dynamic>>().toList();
      }

      final parsed = <AppNotification>[];
      final seenDedupe = <String>{};
      for (final row in rows) {
        final item = AppNotification.tryFromJson(row);
        if (item == null) continue;
        // Strict owner isolation check + deduplication.
        if (item.recipientUserId != session.userId) continue;
        if (!seenDedupe.add(item.dedupeKey)) continue;
        parsed.add(item);
      }

      _notifications.value = List<AppNotification>.unmodifiable(parsed);
      _recomputeUnreadCount();
      return _notifications.value;
    } on NotificationServiceException {
      rethrow;
    } on PostgrestException catch (err) {
      throw NotificationServiceException(
        message: err.message.isNotEmpty
            ? err.message
            : 'Unable to load notifications.',
        isUnauthorized: (err.code ?? '').trim() == '42501',
      );
    } on TimeoutException {
      throw const NotificationServiceException(
        message: 'Timed out loading notifications.',
      );
    } on SocketException {
      throw const NotificationServiceException(
        message: 'No internet connection available.',
      );
    }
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

    final current = _notifications.value;
    final idx = current.indexWhere((n) => n.id == notificationId);
    if (idx != -1 && current[idx].isRead) return;

    final now = DateTime.now();
    if (idx != -1) {
      final updated = List<AppNotification>.from(current);
      updated[idx] = updated[idx].copyWith(isRead: true, readAt: now);
      _notifications.value = List<AppNotification>.unmodifiable(updated);
      _recomputeUnreadCount();
    }

    try {
      await _invokeRpc('mark_notification_read', {
        'p_notification_id': notificationId,
      }).timeout(requestTimeout);
    } on PostgrestException catch (err) {
      throw NotificationServiceException(
        message: err.message,
        isUnauthorized: (err.code ?? '').trim() == '42501',
      );
    }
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

    final now = DateTime.now();
    _notifications.value = List<AppNotification>.unmodifiable(
      _notifications.value.map(
        (n) => n.isRead ? n : n.copyWith(isRead: true, readAt: now),
      ),
    );
    _recomputeUnreadCount();

    try {
      await _invokeRpc('mark_all_notifications_read', const {})
          .timeout(requestTimeout);
    } on PostgrestException catch (err) {
      throw NotificationServiceException(
        message: err.message,
        isUnauthorized: (err.code ?? '').trim() == '42501',
      );
    }
  }

  Future<dynamic> _invokeRpc(String fn, Map<String, dynamic> params) {
    final rpc = rpcFn;
    if (rpc != null) return rpc(fn, params);
    final supabase = client;
    if (supabase == null) return Future.value(null);
    return supabase.rpc(fn, params: params);
  }

  /// Processes an incoming Postgres `INSERT` payload safely and idempotently.
  void ingestNotificationInsert(Map<String, dynamic> rawRecord) {
    final session = _activeSession;
    if (session == null) return;
    final parsed = AppNotification.tryFromJson(rawRecord);
    if (parsed == null || parsed.recipientUserId != session.userId) return;

    final list = List<AppNotification>.from(_notifications.value);
    final existingIdx = list.indexWhere(
      (n) => n.id == parsed.id || n.dedupeKey == parsed.dedupeKey,
    );
    if (existingIdx != -1) {
      return; // Prevent duplicate notifications on replay/reconnect.
    }
    list.insert(0, parsed);
    _notifications.value = List<AppNotification>.unmodifiable(list);
    _recomputeUnreadCount();
  }

  /// Processes an incoming Postgres `UPDATE` payload (e.g. read sync).
  void ingestNotificationUpdate(Map<String, dynamic> rawRecord) {
    final session = _activeSession;
    if (session == null) return;
    final parsed = AppNotification.tryFromJson(rawRecord);
    if (parsed == null || parsed.recipientUserId != session.userId) return;

    final list = List<AppNotification>.from(_notifications.value);
    final idx = list.indexWhere((n) => n.id == parsed.id);
    if (idx != -1) {
      list[idx] = parsed;
      _notifications.value = List<AppNotification>.unmodifiable(list);
      _recomputeUnreadCount();
    }
  }

  void ingestIncidentEvent(IncidentRealtimeEvent event) {
    if (_activeSession == null || _incidentStream.isClosed) return;
    _incidentStream.add(event);
  }

  void _recomputeUnreadCount() {
    _unreadCount.value = _notifications.value.where((n) => !n.isRead).length;
  }

  Future<void> _teardownChannelAndClear() async {
    final channel = _channel;
    _channel = null;
    if (channel != null && client != null) {
      await client!.removeChannel(channel);
    }
    _testUnsubscribeCallback?.call();
    _testUnsubscribeCallback = null;
    _activeSession = null;
    _realtimeState.value = RealtimeConnectionState.disconnected;
    _notifications.value = const [];
    _unreadCount.value = 0;
    await pushGateway.unregisterSession();
  }

  @override
  Future<void> disposeService() async {
    await _teardownChannelAndClear();
    if (!_incidentStream.isClosed) {
      await _incidentStream.close();
    }
    _notifications.dispose();
    _unreadCount.dispose();
    _realtimeState.dispose();
  }
}
