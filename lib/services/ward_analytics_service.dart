import '../models/ward_analytics_models.dart';

/// Structured error kinds covering authentication, RLS/RBAC denials, missing
/// backend RPC migrations, offline connectivity, and malformed requests.
enum WardAnalyticsFailureKind {
  unauthorized,
  invalidQuery,
  rpcNotDeployed,
  offlineOrTimeout,
  serverError,
}

/// Domain exception raised by [WardAnalyticsService] implementations so callers
/// (e.g. Task 7C.2 dashboards) can render precise unauthorized/offline/error states.
class WardAnalyticsException implements Exception {
  const WardAnalyticsException({
    required this.kind,
    required this.message,
  });

  final WardAnalyticsFailureKind kind;
  final String message;

  @override
  String toString() => message;
}

/// Service interface for querying role-scoped, aggregated ward cleanliness
/// intelligence without exposing citizen PII or raw incident tables.
abstract interface class WardAnalyticsService {
  Future<WardAnalyticsResult> fetchWardAnalytics([
    WardAnalyticsQuery query = const WardAnalyticsQuery(),
  ]);
}
