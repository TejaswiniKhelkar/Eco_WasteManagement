import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/cleanliness_dashboard_models.dart';
import '../models/waste_report.dart';
import 'ward_analytics_service.dart';
import 'waste_report_service.dart';

typedef TrendsRpcCaller = Future<dynamic> Function(
  String functionName,
  Map<String, dynamic> params,
);

/// Abstraction fetching daily, weekly, and monthly incident & verified cleanup
/// trends for authorized municipal operations users.
abstract interface class WardTrendsService {
  Future<List<CleanlinessTrendPoint>> fetchTrends({
    String? wardId,
    TrendGranularity granularity = TrendGranularity.daily,
    WasteReportStatus? statusFilter,
    DateTime? since,
    DateTime? until,
    int limit = 30,
  });
}

/// Supabase RPC-backed implementation calling `get_ward_cleanliness_trends`
/// (`migration 0010`) with strict RBAC mapping.
class SupabaseWardTrendsService implements WardTrendsService {
  const SupabaseWardTrendsService({
    required SupabaseClient this.client,
    this.requestTimeout = const Duration(seconds: 12),
  })  : _rpcCaller = null,
        _userIdReader = null;

  @visibleForTesting
  const SupabaseWardTrendsService.testable(
    this._rpcCaller, {
    String? Function()? currentUserId,
    this.requestTimeout = const Duration(seconds: 12),
  })  : client = null,
        _userIdReader = currentUserId;

  final SupabaseClient? client;
  final TrendsRpcCaller? _rpcCaller;
  final String? Function()? _userIdReader;
  final Duration requestTimeout;

  String? get _currentUserId =>
      _userIdReader != null ? _userIdReader() : client?.auth.currentUser?.id;

  Future<dynamic> _invokeRpc(String fn, Map<String, dynamic> params) {
    final caller = _rpcCaller;
    if (caller != null) return caller(fn, params);
    return client!.rpc(fn, params: params);
  }

  @override
  Future<List<CleanlinessTrendPoint>> fetchTrends({
    String? wardId,
    TrendGranularity granularity = TrendGranularity.daily,
    WasteReportStatus? statusFilter,
    DateTime? since,
    DateTime? until,
    int limit = 30,
  }) async {
    if (since != null && until != null && since.isAfter(until)) {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.invalidQuery,
        message: 'Start date must not be after end date.',
      );
    }

    if (_currentUserId == null) {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.unauthorized,
        message: 'Sign in is required to view cleanliness trends.',
      );
    }

    final safeLimit = limit.clamp(1, 90);

    try {
      final response = await _invokeRpc(
        'get_ward_cleanliness_trends',
        {
          'p_ward_id': wardId,
          'p_granularity': granularity.apiKey,
          'p_status': statusFilter?.apiKey,
          'p_since': since?.toUtc().toIso8601String(),
          'p_until': until?.toUtc().toIso8601String(),
          'p_limit': safeLimit,
        },
      ).timeout(requestTimeout);

      final rows = (response as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final points = <CleanlinessTrendPoint>[];
      for (final row in rows) {
        final parsed = CleanlinessTrendPoint.tryFromRpcJson(row);
        if (parsed != null) points.add(parsed);
      }

      points.sort((a, b) => a.bucketStart.compareTo(b.bucketStart));
      return List<CleanlinessTrendPoint>.unmodifiable(points);
    } on WardAnalyticsException {
      rethrow;
    } on PostgrestException catch (error) {
      final code = (error.code ?? '').trim().toUpperCase();
      final lowerMsg = error.message.toLowerCase();
      if (code == '42501' ||
          lowerMsg.contains('not authorized') ||
          lowerMsg.contains('restricted') ||
          lowerMsg.contains('permission denied')) {
        throw const WardAnalyticsException(
          kind: WardAnalyticsFailureKind.unauthorized,
          message: 'You are not authorized to access municipal trends.',
        );
      }
      if (code == 'PGRST202' || code == '42883') {
        throw const WardAnalyticsException(
          kind: WardAnalyticsFailureKind.rpcNotDeployed,
          message:
              'Cleanliness trends RPC (migration 0010_cleanliness_trends_rpc.sql) is not yet deployed in Supabase.',
        );
      }
      throw WardAnalyticsException(
        kind: WardAnalyticsFailureKind.serverError,
        message: error.message.isNotEmpty
            ? error.message
            : 'Unable to load cleanliness trends.',
      );
    } on TimeoutException {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.offlineOrTimeout,
        message: 'Timed out loading cleanliness trends.',
      );
    } on SocketException {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.offlineOrTimeout,
        message: 'No internet connection available to load trends.',
      );
    }
  }
}

/// Deterministic local/demo trend aggregator over [WasteReportService] records.
class LocalWardTrendsService implements WardTrendsService {
  const LocalWardTrendsService({
    required this.reportService,
    this.verifiedIncidentIds = const {},
  });

  final WasteReportService reportService;
  final Set<String> verifiedIncidentIds;

  @override
  Future<List<CleanlinessTrendPoint>> fetchTrends({
    String? wardId,
    TrendGranularity granularity = TrendGranularity.daily,
    WasteReportStatus? statusFilter,
    DateTime? since,
    DateTime? until,
    int limit = 30,
  }) async {
    if (since != null && until != null && since.isAfter(until)) {
      throw const WardAnalyticsException(
        kind: WardAnalyticsFailureKind.invalidQuery,
        message: 'Start date must not be after end date.',
      );
    }

    final reports = await reportService.fetchReports();

    // Canonicalize citizen reports first.
    final canonical = <String, _TrendIncident>{};
    for (final r in reports) {
      if (wardId != null && r.areaId != wardId) continue;
      if (statusFilter != null && r.status != statusFilter) continue;
      if (since != null && r.reportedAt.isBefore(since)) continue;
      if (until != null && r.reportedAt.isAfter(until)) continue;

      final key = (r.incidentId?.trim().isNotEmpty ?? false)
          ? r.incidentId!.trim()
          : r.id.trim();
      if (key.isEmpty) continue;

      final existing = canonical[key];
      if (existing == null) {
        canonical[key] = _TrendIncident(
          id: key,
          reportedAt: r.reportedAt,
          status: r.status,
          isVerifiedResolution: r.status == WasteReportStatus.resolved &&
              verifiedIncidentIds.contains(key),
          citizenReports: 1,
        );
      } else {
        existing.citizenReports++;
      }
    }

    final buckets = <DateTime, _TrendBucketAccumulator>{};
    for (final item in canonical.values) {
      final bucket = _truncateDate(item.reportedAt, granularity);
      final acc = buckets.putIfAbsent(bucket, _TrendBucketAccumulator.new);
      acc.reported++;
      acc.citizenReports += item.citizenReports;
      if (item.status == WasteReportStatus.resolved) {
        if (item.isVerifiedResolution) {
          acc.verifiedResolved++;
        } else {
          acc.unverifiedResolved++;
        }
      }
    }

    final points = buckets.entries
        .map(
          (entry) => CleanlinessTrendPoint(
            bucketStart: entry.key,
            reportedIncidents: entry.value.reported,
            verifiedResolvedIncidents: entry.value.verifiedResolved,
            unverifiedResolvedIncidents: entry.value.unverifiedResolved,
            citizenReportsCount: entry.value.citizenReports,
          ),
        )
        .toList()
      ..sort((a, b) => a.bucketStart.compareTo(b.bucketStart));

    final safeLimit = limit.clamp(1, 90);
    if (points.length > safeLimit) {
      return List<CleanlinessTrendPoint>.unmodifiable(
        points.sublist(points.length - safeLimit),
      );
    }
    return List<CleanlinessTrendPoint>.unmodifiable(points);
  }

  static DateTime _truncateDate(DateTime date, TrendGranularity granularity) {
    final local = date.toLocal();
    return switch (granularity) {
      TrendGranularity.daily => DateTime(local.year, local.month, local.day),
      TrendGranularity.weekly => DateTime(local.year, local.month, local.day)
          .subtract(Duration(days: local.weekday - 1)),
      TrendGranularity.monthly => DateTime(local.year, local.month),
    };
  }
}

class _TrendIncident {
  _TrendIncident({
    required this.id,
    required this.reportedAt,
    required this.status,
    required this.isVerifiedResolution,
    required this.citizenReports,
  });

  final String id;
  final DateTime reportedAt;
  final WasteReportStatus status;
  final bool isVerifiedResolution;
  int citizenReports;
}

class _TrendBucketAccumulator {
  int reported = 0;
  int verifiedResolved = 0;
  int unverifiedResolved = 0;
  int citizenReports = 0;
}
