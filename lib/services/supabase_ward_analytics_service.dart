import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/ward_analytics_models.dart';
import 'ward_analytics_service.dart';

typedef WardRpcCaller = Future<dynamic> Function(
  String functionName,
  Map<String, dynamic> params,
);

/// Supabase PostGIS RPC-backed implementation calling
/// `get_ward_incident_analytics` and optionally
/// `get_unassigned_ward_incident_summary` (`migration 0008`).
///
/// Respects RLS and RBAC strictly: maps PostgreSQL `42501` privilege/scope
/// errors to [WardAnalyticsFailureKind.unauthorized] and never falls back to
/// unrestricted table queries.
class SupabaseWardAnalyticsService implements WardAnalyticsService {
  const SupabaseWardAnalyticsService({
    required SupabaseClient this.client,
    this.requestTimeout = const Duration(seconds: 12),
  })  : _rpcCaller = null,
        _userIdReader = null;

  @visibleForTesting
  const SupabaseWardAnalyticsService.testable({
    required WardRpcCaller rpcCaller,
    String? Function()? currentUserId,
    this.requestTimeout = const Duration(seconds: 12),
  })  : client = null,
        _rpcCaller = rpcCaller,
        _userIdReader = currentUserId;

  final SupabaseClient? client;
  final WardRpcCaller? _rpcCaller;
  final String? Function()? _userIdReader;
  final Duration requestTimeout;

  String? get _currentUserId =>
      _userIdReader != null ? _userIdReader() : client?.auth.currentUser?.id;

  Future<dynamic> _invokeRpc(String fn, Map<String, dynamic> params) {
    final caller = _rpcCaller;
    if (caller != null) {
      return caller(fn, params);
    }
    return client!.rpc(fn, params: params);
  }

  @override
  Future<WardAnalyticsResult> fetchWardAnalytics([
    WardAnalyticsQuery query = const WardAnalyticsQuery(),
  ]) async {
    if (!query.hasValidDateRange) {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.invalidQuery,
        message: 'Start date must not be after end date.',
      );
    }

    if (_currentUserId == null) {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.unauthorized,
        message: 'Sign in is required to view ward cleanliness analytics.',
      );
    }

    final safeLimit = query.limit.clamp(1, 250);
    final safeOffset = query.offset < 0 ? 0 : query.offset;
    final fetchLimit = safeLimit < 250 ? safeLimit + 1 : 250;

    try {
      final wardFuture = _invokeRpc(
        'get_ward_incident_analytics',
        {
          'p_ward_id': query.wardId,
          'p_level': query.level?.apiKey,
          'p_since': query.since?.toUtc().toIso8601String(),
          'p_until': query.until?.toUtc().toIso8601String(),
          'p_limit': fetchLimit,
          'p_offset': safeOffset,
        },
      ).timeout(requestTimeout);

      final dynamic wardResponse;
      dynamic unassignedResponse;

      if (query.includeUnassignedSummary) {
        final unassignedFuture = _invokeRpc(
          'get_unassigned_ward_incident_summary',
          {
            'p_since': query.since?.toUtc().toIso8601String(),
            'p_until': query.until?.toUtc().toIso8601String(),
          },
        ).timeout(requestTimeout);

        final results = await Future.wait<dynamic>([
          wardFuture,
          unassignedFuture,
        ]);
        wardResponse = results[0];
        unassignedResponse = results[1];
      } else {
        wardResponse = await wardFuture;
      }

      final wardRows = (wardResponse as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final parsedWards = <WardAggregationSummary>[];
      for (final row in wardRows) {
        final summary = WardAggregationSummary.tryFromRpcJson(row);
        if (summary != null) {
          parsedWards.add(summary);
        }
      }

      final hasMoreWards =
          safeLimit < 250 && parsedWards.length > safeLimit;
      final page = hasMoreWards
          ? parsedWards.sublist(0, safeLimit)
          : parsedWards;

      UnassignedWardSummary? unassignedSummary;
      if (query.includeUnassignedSummary && unassignedResponse != null) {
        if (unassignedResponse is List && unassignedResponse.isNotEmpty) {
          final first = unassignedResponse.first;
          if (first is Map<String, dynamic>) {
            unassignedSummary = UnassignedWardSummary.fromRpcJson(first);
          }
        } else if (unassignedResponse is Map<String, dynamic>) {
          unassignedSummary =
              UnassignedWardSummary.fromRpcJson(unassignedResponse);
        }
      }

      return WardAnalyticsResult(
        wards: List<WardAggregationSummary>.unmodifiable(page),
        hasMoreWards: hasMoreWards,
        unassignedSummary: unassignedSummary,
        isSupabaseBacked: true,
        fetchedAt: DateTime.now(),
      );
    } on WardAnalyticsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestException(error);
    } on TimeoutException {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.offlineOrTimeout,
        message: 'Timed out loading ward analytics. Check your connection and retry.',
      );
    } on SocketException {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.offlineOrTimeout,
        message: 'No internet connection available to load ward analytics.',
      );
    } catch (error) {
      final msg = error.toString().toLowerCase();
      if (msg.contains('socket') ||
          msg.contains('network') ||
          msg.contains('connection') ||
          msg.contains('clientexception')) {
        throw const WardAnalyticsException(
          kind: WardAnalyticsFailureKind.offlineOrTimeout,
          message: 'Network error while loading ward analytics.',
        );
      }
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.serverError,
        message: 'Unable to load ward analytics right now.',
      );
    }
  }

  WardAnalyticsException _mapPostgrestException(PostgrestException error) {
    final code = (error.code ?? '').trim().toUpperCase();
    final lowerMsg = error.message.toLowerCase();

    if (code == '42501' ||
        lowerMsg.contains('not authorized') ||
        lowerMsg.contains('authentication is required') ||
        lowerMsg.contains('active user profile') ||
        lowerMsg.contains('no active authority') ||
        lowerMsg.contains('no active team') ||
        lowerMsg.contains('permission denied')) {
      return const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.unauthorized,
        message: 'You are not authorized to access these ward analytics.',
      );
    }

    if (code == 'PGRST202' || code == '42883') {
      return const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.rpcNotDeployed,
        message:
            'Ward analytics RPC (migration 0008_ward_intelligence_aggregation.sql) is not yet deployed in Supabase.',
      );
    }

    if (code == '22007' || code == '22023' || lowerMsg.contains('invalid')) {
      return const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.invalidQuery,
        message: 'Invalid ward analytics query parameters.',
      );
    }

    return WardAnalyticsException(
      kind: WardAnalyticsFailureKind.serverError,
      message: error.message.isNotEmpty
          ? error.message
          : 'Failed to retrieve ward analytics.',
    );
  }
}
