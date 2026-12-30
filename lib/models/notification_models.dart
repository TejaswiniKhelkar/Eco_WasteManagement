import 'package:flutter/foundation.dart';

import 'auth_models.dart';

/// Semantic categories for role-scoped EcoCycle notifications.
enum AppNotificationCategory {
  reportUpdate('report_update', 'Report Updates'),
  dispatch('dispatch', 'Dispatch'),
  proofVerification('proof_verification', 'Proof Verification'),
  resolution('resolution', 'Resolutions'),
  system('system', 'System');

  const AppNotificationCategory(this.apiKey, this.label);

  final String apiKey;
  final String label;

  static AppNotificationCategory fromApiKey(String? raw) {
    for (final value in AppNotificationCategory.values) {
      if (value.apiKey == raw) return value;
    }
    return AppNotificationCategory.reportUpdate;
  }
}

/// Live connection state of the real-time incident/notification channel.
enum RealtimeConnectionState {
  disconnected('Disconnected'),
  connecting('Connecting'),
  subscribed('Realtime Active'),
  localOnly('Local Sync'),
  error('Sync Interrupted');

  const RealtimeConnectionState(this.label);

  final String label;
}

/// Privacy-safe notification record owned by a single authenticated user.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.recipientUserId,
    required this.recipientRole,
    required this.eventKey,
    required this.dedupeKey,
    required this.category,
    required this.title,
    required this.body,
    required this.createdAt,
    this.isRead = false,
    this.readAt,
    this.incidentId,
    this.reportId,
    this.metadata = const <String, dynamic>{},
  });

  final String id;
  final String recipientUserId;
  final AppUserRole recipientRole;
  final String eventKey;
  final String dedupeKey;
  final AppNotificationCategory category;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;
  final DateTime? readAt;
  final String? incidentId;
  final String? reportId;
  final Map<String, dynamic> metadata;

  String? get rejectionReason =>
      (metadata['rejection_reason'] as String?)?.trim();

  bool get hasNavigationTarget =>
      (incidentId != null && incidentId!.trim().isNotEmpty) ||
      (reportId != null && reportId!.trim().isNotEmpty);

  AppNotification copyWith({
    bool? isRead,
    DateTime? readAt,
  }) {
    return AppNotification(
      id: id,
      recipientUserId: recipientUserId,
      recipientRole: recipientRole,
      eventKey: eventKey,
      dedupeKey: dedupeKey,
      category: category,
      title: title,
      body: body,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      incidentId: incidentId,
      reportId: reportId,
      metadata: metadata,
    );
  }

  static AppNotification? tryFromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final recipientId = (json['recipient_user_id'] as String? ?? '').trim();
    final title = (json['title'] as String? ?? '').trim();
    final body = (json['body'] as String? ?? '').trim();
    final createdAt = DateTime.tryParse(json['created_at'] as String? ?? '');
    if (id.isEmpty ||
        recipientId.isEmpty ||
        title.isEmpty ||
        body.isEmpty ||
        createdAt == null) {
      return null;
    }

    final rawMeta = json['metadata'];
    final safeMeta = rawMeta is Map<String, dynamic>
        ? Map<String, dynamic>.unmodifiable(rawMeta)
        : const <String, dynamic>{};

    return AppNotification(
      id: id,
      recipientUserId: recipientId,
      recipientRole:
          AppUserRole.fromApiKey(json['recipient_role'] as String?),
      eventKey: (json['event_key'] as String? ?? 'update').trim(),
      dedupeKey: (json['dedupe_key'] as String? ?? id).trim(),
      category:
          AppNotificationCategory.fromApiKey(json['category'] as String?),
      title: title,
      body: body,
      isRead: json['is_read'] == true,
      createdAt: createdAt.toLocal(),
      readAt:
          DateTime.tryParse(json['read_at'] as String? ?? '')?.toLocal(),
      incidentId: (json['incident_id'] as String?)?.trim(),
      reportId: (json['report_id'] as String?)?.trim(),
      metadata: safeMeta,
    );
  }
}

/// Event emitted when a tracked incident, resolution, or report updates via
/// Supabase Realtime or local synchronization so open screens refresh cleanly.
@immutable
class IncidentRealtimeEvent {
  const IncidentRealtimeEvent({
    required this.table,
    required this.eventType,
    required this.receivedAt,
    this.incidentId,
    this.reportId,
  });

  final String table;
  final String eventType;
  final DateTime receivedAt;
  final String? incidentId;
  final String? reportId;
}

class NotificationServiceException implements Exception {
  const NotificationServiceException({
    required this.message,
    this.isUnauthorized = false,
  });

  final String message;
  final bool isUnauthorized;

  @override
  String toString() => message;
}
