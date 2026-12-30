import 'package:flutter/foundation.dart';

import '../models/auth_models.dart';
import '../models/notification_models.dart';

/// Abstraction for future push notification registration (e.g., FCM) cleanly
/// decoupled from core in-app notification state.
///
/// Device push notifications are NOT claimed active until Firebase / FCM is
/// explicitly configured and tested.
abstract interface class PushNotificationGateway {
  bool get isPushConfigured;

  Future<void> syncSessionToken(AuthUserSession? session);

  Future<void> unregisterSession();
}

/// Default no-op push gateway used until FCM push credentials are added.
class UnconfiguredPushNotificationGateway implements PushNotificationGateway {
  const UnconfiguredPushNotificationGateway();

  @override
  bool get isPushConfigured => false;

  @override
  Future<void> syncSessionToken(AuthUserSession? session) async {}

  @override
  Future<void> unregisterSession() async {}
}

/// Reactive in-app notification & realtime synchronization contract supporting
/// citizen, municipal authority, collection team, and admin sessions.
abstract interface class NotificationService {
  ValueListenable<List<AppNotification>> get notifications;

  ValueListenable<int> get unreadCount;

  ValueListenable<RealtimeConnectionState> get realtimeState;

  Stream<IncidentRealtimeEvent> get incidentUpdates;

  Future<void> initializeForSession(AuthUserSession? session);

  Future<List<AppNotification>> fetchNotifications({int limit = 60});

  Future<void> markAsRead(String notificationId);

  Future<void> markAllAsRead();

  Future<void> disposeService();
}
