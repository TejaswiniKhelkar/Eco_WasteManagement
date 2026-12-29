import 'package:flutter/foundation.dart';

import 'waste_report.dart';

/// Aligned with `public.administrative_level` ENUM in PostgreSQL (`0001`).
enum AdministrativeLevel {
  city('city', 'City'),
  ward('ward', 'Ward'),
  village('village', 'Village'),
  locality('locality', 'Locality'),
  street('street', 'Street');

  const AdministrativeLevel(this.apiKey, this.label);

  final String apiKey;
  final String label;

  static AdministrativeLevel? tryFromApiKey(String? raw) {
    for (final level in AdministrativeLevel.values) {
      if (level.apiKey == raw) return level;
    }
    return null;
  }

  static AdministrativeLevel fromApiKey(String? raw) {
    return tryFromApiKey(raw) ?? AdministrativeLevel.ward;
  }
}

/// Honest indicator of whether a ward has enough canonical incident records
/// to derive a reliable verified resolution percentage.
enum WardDataAvailability {
  available('Available'),
  insufficientData('Insufficient Data'),
  noIncidents('No Incidents');

  const WardDataAvailability(this.label);

  final String label;
}

/// Filter parameters for querying bounded ward aggregation analytics.
@immutable
class WardAnalyticsQuery {
  const WardAnalyticsQuery({
    this.wardId,
    this.level,
    this.since,
    this.until,
    this.includeUnassignedSummary = false,
    this.limit = 100,
    this.offset = 0,
  });

  final String? wardId;
  final AdministrativeLevel? level;
  final DateTime? since;
  final DateTime? until;
  final bool includeUnassignedSummary;
  final int limit;
  final int offset;

  bool get hasValidDateRange =>
      since == null || until == null || !since!.isAfter(until!);
}

/// Privacy-safe ward-level aggregation of canonical `public.waste_incidents`.
///
/// Tracks physical incidents separately from `totalCitizenReports` and keeps
/// `verifiedResolvedIncidents` distinct from unverified `resolvedIncidents`.
@immutable
class WardAggregationSummary {
  const WardAggregationSummary({
    required this.wardId,
    required this.wardName,
    required this.level,
    required this.totalIncidents,
    required this.submittedIncidents,
    required this.underReviewIncidents,
    required this.inProgressIncidents,
    required this.resolvedIncidents,
    required this.verifiedResolvedIncidents,
    required this.totalCitizenReports,
    this.wardCode,
    this.parentId,
    this.city,
    this.village,
    this.area,
    this.hasBoundary = false,
    this.hasCentroid = false,
    this.lastUpdatedAt,
  });

  static const int minIncidentsForReliablePercentage = 3;

  final String wardId;
  final String wardName;
  final String? wardCode;
  final AdministrativeLevel level;
  final String? parentId;
  final String? city;
  final String? village;
  final String? area;
  final bool hasBoundary;
  final bool hasCentroid;
  final int totalIncidents;
  final int submittedIncidents;
  final int underReviewIncidents;
  final int inProgressIncidents;
  final int resolvedIncidents;
  final int verifiedResolvedIncidents;
  final int totalCitizenReports;
  final DateTime? lastUpdatedAt;

  int get activeIncidents =>
      submittedIncidents + underReviewIncidents + inProgressIncidents;

  int get unverifiedResolvedIncidents =>
      (resolvedIncidents - verifiedResolvedIncidents).clamp(0, resolvedIncidents);

  WardDataAvailability get dataAvailability {
    if (totalIncidents <= 0) return WardDataAvailability.noIncidents;
    if (totalIncidents < minIncidentsForReliablePercentage) {
      return WardDataAvailability.insufficientData;
    }
    return WardDataAvailability.available;
  }

  bool get hasSufficientData =>
      dataAvailability == WardDataAvailability.available;

  /// Verified resolution rate percentage (`0..100`) only when [hasSufficientData]
  /// is true; returns `null` when insufficient data exists so UI never shows
  /// misleading cleanliness scores.
  double? get verifiedResolutionRatePercent {
    if (!hasSufficientData || totalIncidents <= 0) return null;
    final clampedVerified = verifiedResolvedIncidents.clamp(0, totalIncidents);
    return (clampedVerified / totalIncidents) * 100.0;
  }

  String? get localitySubtitle {
    final parts = <String>[
      if (area != null && area!.isNotEmpty) area!,
      if (village != null && village!.isNotEmpty) village!,
      if (city != null && city!.isNotEmpty) city!,
    ];
    return parts.isEmpty ? null : parts.join(' • ');
  }

  /// Parses an RPC row strictly using expected non-PII columns, returning `null`
  /// if required identity fields (`ward_id`, `ward_name`) are missing or empty.
  static WardAggregationSummary? tryFromRpcJson(Map<String, dynamic> json) {
    final rawWardId = (json['ward_id'] as String? ?? '').trim();
    final rawWardName = (json['ward_name'] as String? ?? '').trim();
    if (rawWardId.isEmpty || rawWardName.isEmpty) {
      return null;
    }

    final total = _nonNegInt(json['total_incidents']);
    final submitted = _nonNegInt(json['submitted_incidents']);
    final underReview = _nonNegInt(json['under_review_incidents']);
    final inProgress = _nonNegInt(json['in_progress_incidents']);
    final resolved = _nonNegInt(json['resolved_incidents']);
    final verified = _nonNegInt(json['verified_resolved_incidents'])
        .clamp(0, resolved);
    final reports = _nonNegInt(json['total_citizen_reports']);

    return WardAggregationSummary(
      wardId: rawWardId,
      wardName: rawWardName,
      wardCode: _clean(json['ward_code'] as String?),
      level: AdministrativeLevel.fromApiKey(json['ward_level'] as String?),
      parentId: _clean(json['parent_id'] as String?),
      city: _clean(json['city'] as String?),
      village: _clean(json['village'] as String?),
      area: _clean(json['area'] as String?),
      hasBoundary: json['has_boundary'] == true,
      hasCentroid: json['has_centroid'] == true,
      totalIncidents: total,
      submittedIncidents: submitted,
      underReviewIncidents: underReview,
      inProgressIncidents: inProgress,
      resolvedIncidents: resolved,
      verifiedResolvedIncidents: verified,
      totalCitizenReports: reports < total ? total : reports,
      lastUpdatedAt: DateTime.tryParse(
        json['last_updated_at'] as String? ?? '',
      ),
    );
  }
}

/// Separate accounting for canonical incidents that have no `ward_id`
/// assigned in `waste_incidents`, avoiding fake ward creation.
@immutable
class UnassignedWardSummary {
  const UnassignedWardSummary({
    required this.totalIncidents,
    required this.submittedIncidents,
    required this.underReviewIncidents,
    required this.inProgressIncidents,
    required this.resolvedIncidents,
    required this.verifiedResolvedIncidents,
    required this.totalCitizenReports,
    this.lastUpdatedAt,
  });

  const UnassignedWardSummary.empty()
      : totalIncidents = 0,
        submittedIncidents = 0,
        underReviewIncidents = 0,
        inProgressIncidents = 0,
        resolvedIncidents = 0,
        verifiedResolvedIncidents = 0,
        totalCitizenReports = 0,
        lastUpdatedAt = null;

  final int totalIncidents;
  final int submittedIncidents;
  final int underReviewIncidents;
  final int inProgressIncidents;
  final int resolvedIncidents;
  final int verifiedResolvedIncidents;
  final int totalCitizenReports;
  final DateTime? lastUpdatedAt;

  bool get isEmpty => totalIncidents <= 0;
  int get activeIncidents =>
      submittedIncidents + underReviewIncidents + inProgressIncidents;

  factory UnassignedWardSummary.fromRpcJson(Map<String, dynamic> json) {
    final total = _nonNegInt(json['total_incidents']);
    final resolved = _nonNegInt(json['resolved_incidents']);
    final verified = _nonNegInt(json['verified_resolved_incidents'])
        .clamp(0, resolved);
    final reports = _nonNegInt(json['total_citizen_reports']);

    return UnassignedWardSummary(
      totalIncidents: total,
      submittedIncidents: _nonNegInt(json['submitted_incidents']),
      underReviewIncidents: _nonNegInt(json['under_review_incidents']),
      inProgressIncidents: _nonNegInt(json['in_progress_incidents']),
      resolvedIncidents: resolved,
      verifiedResolvedIncidents: verified,
      totalCitizenReports: reports < total ? total : reports,
      lastUpdatedAt: DateTime.tryParse(
        json['last_updated_at'] as String? ?? '',
      ),
    );
  }
}

/// Complete response container returned by [WardAnalyticsService.fetchWardAnalytics].
@immutable
class WardAnalyticsResult {
  const WardAnalyticsResult({
    required this.wards,
    required this.hasMoreWards,
    required this.isSupabaseBacked,
    this.unassignedSummary,
    this.fetchedAt,
  });

  final List<WardAggregationSummary> wards;
  final UnassignedWardSummary? unassignedSummary;
  final bool hasMoreWards;
  final bool isSupabaseBacked;
  final DateTime? fetchedAt;

  bool get isEmpty =>
      wards.isEmpty && (unassignedSummary == null || unassignedSummary!.isEmpty);
}

/// Canonical aggregation record used by [WardAggregationEngine] when computing
/// ward statistics from local/demo report records.
@immutable
class WardDescriptor {
  const WardDescriptor({
    required this.wardId,
    required this.wardName,
    this.wardCode,
    this.level = AdministrativeLevel.ward,
    this.parentId,
    this.city,
    this.village,
    this.area,
    this.hasBoundary = false,
    this.hasCentroid = false,
  });

  final String wardId;
  final String wardName;
  final String? wardCode;
  final AdministrativeLevel level;
  final String? parentId;
  final String? city;
  final String? village;
  final String? area;
  final bool hasBoundary;
  final bool hasCentroid;
}

/// Pure canonical aggregation engine preserving strict separation between
/// physical `waste_incidents` and citizen `waste_reports`, and separating
/// unverified cleanups from verified resolutions.
abstract final class WardAggregationEngine {
  /// Aggregates [reports] along with optional verified-incident IDs
  /// ([verifiedIncidentIds]) across known [wards], keeping any reports whose
  /// `areaId` (`ward_id`) is `null` or unmapped inside [UnassignedWardSummary].
  static WardAnalyticsResult aggregateLocalReports({
    required Iterable<WasteReport> reports,
    Iterable<WardDescriptor> wards = const [],
    Set<String> verifiedIncidentIds = const {},
    WardAnalyticsQuery query = const WardAnalyticsQuery(),
  }) {
    if (!query.hasValidDateRange) {
      throw ArgumentError('since must not be after until.');
    }

    // Step 1: Collapse citizen reports into canonical physical incidents.
    final canonicalIncidents = <String, _CanonicalIncidentAccumulator>{};

    for (final report in reports) {
      if (query.since != null && report.reportedAt.isBefore(query.since!)) {
        continue;
      }
      if (query.until != null && report.reportedAt.isAfter(query.until!)) {
        continue;
      }

      final canonicalKey = (report.incidentId?.trim().isNotEmpty ?? false)
          ? report.incidentId!.trim()
          : report.id.trim();
      if (canonicalKey.isEmpty) continue;

      final wardId = _clean(report.areaId);
      final activityAt = report.updatedAt ?? report.reportedAt;
      final existing = canonicalIncidents[canonicalKey];
      if (existing == null) {
        canonicalIncidents[canonicalKey] = _CanonicalIncidentAccumulator(
          incidentId: canonicalKey,
          wardId: wardId,
          status: report.status,
          citizenReportCount: 1,
          isVerifiedResolution: report.status == WasteReportStatus.resolved &&
              verifiedIncidentIds.contains(canonicalKey),
          lastUpdatedAt: activityAt,
        );
      } else {
        existing.citizenReportCount += 1;
        existing.wardId ??= wardId;
        if (activityAt.isAfter(existing.lastUpdatedAt)) {
          existing.lastUpdatedAt = activityAt;
          existing.status = report.status;
          existing.isVerifiedResolution =
              report.status == WasteReportStatus.resolved &&
                  verifiedIncidentIds.contains(canonicalKey);
        }
      }
    }

    // Step 2: Bucket canonical incidents strictly by real known ward descriptors;
    // unassigned or unknown ward IDs go to UnassignedWardSummary without inventing wards.
    final wardMap = <String, WardDescriptor>{
      for (final w in wards) w.wardId: w,
    };
    final perWardBuckets = <String, _StatusCounters>{
      for (final w in wards) w.wardId: _StatusCounters(),
    };
    final unassigned = _StatusCounters();

    for (final incident in canonicalIncidents.values) {
      final wardId = incident.wardId;
      final bucket = wardId != null ? perWardBuckets[wardId] : null;
      if (bucket == null) {
        unassigned.add(incident);
      } else {
        bucket.add(incident);
      }
    }

    final summaries = <WardAggregationSummary>[];
    for (final entry in wardMap.entries) {
      final descriptor = entry.value;
      if (query.wardId != null && descriptor.wardId != query.wardId) continue;
      if (query.level != null && descriptor.level != query.level) continue;

      final counters = perWardBuckets[descriptor.wardId]!;
      summaries.add(
        WardAggregationSummary(
          wardId: descriptor.wardId,
          wardName: descriptor.wardName,
          wardCode: descriptor.wardCode,
          level: descriptor.level,
          parentId: descriptor.parentId,
          city: descriptor.city,
          village: descriptor.village,
          area: descriptor.area,
          hasBoundary: descriptor.hasBoundary,
          hasCentroid: descriptor.hasCentroid,
          totalIncidents: counters.totalIncidents,
          submittedIncidents: counters.submitted,
          underReviewIncidents: counters.underReview,
          inProgressIncidents: counters.inProgress,
          resolvedIncidents: counters.resolved,
          verifiedResolvedIncidents: counters.verifiedResolved,
          totalCitizenReports: counters.totalCitizenReports,
          lastUpdatedAt: counters.lastUpdatedAt,
        ),
      );
    }

    summaries.sort((a, b) {
      final byTotal = b.totalIncidents.compareTo(a.totalIncidents);
      if (byTotal != 0) return byTotal;
      return a.wardName.compareTo(b.wardName);
    });

    final safeLimit = query.limit.clamp(1, 250);
    final safeOffset = query.offset < 0 ? 0 : query.offset;
    final page = safeOffset >= summaries.length
        ? const <WardAggregationSummary>[]
        : summaries.sublist(
            safeOffset,
            (safeOffset + safeLimit).clamp(safeOffset, summaries.length),
          );

    return WardAnalyticsResult(
      wards: List<WardAggregationSummary>.unmodifiable(page),
      hasMoreWards: safeOffset + page.length < summaries.length,
      isSupabaseBacked: false,
      unassignedSummary: query.includeUnassignedSummary
          ? UnassignedWardSummary(
              totalIncidents: unassigned.totalIncidents,
              submittedIncidents: unassigned.submitted,
              underReviewIncidents: unassigned.underReview,
              inProgressIncidents: unassigned.inProgress,
              resolvedIncidents: unassigned.resolved,
              verifiedResolvedIncidents: unassigned.verifiedResolved,
              totalCitizenReports: unassigned.totalCitizenReports,
              lastUpdatedAt: unassigned.lastUpdatedAt,
            )
          : null,
      fetchedAt: DateTime.now(),
    );
  }
}

class _CanonicalIncidentAccumulator {
  _CanonicalIncidentAccumulator({
    required this.incidentId,
    required this.wardId,
    required this.status,
    required this.citizenReportCount,
    required this.isVerifiedResolution,
    required this.lastUpdatedAt,
  });

  final String incidentId;
  String? wardId;
  WasteReportStatus status;
  int citizenReportCount;
  bool isVerifiedResolution;
  DateTime lastUpdatedAt;
}

class _StatusCounters {
  int totalIncidents = 0;
  int submitted = 0;
  int underReview = 0;
  int inProgress = 0;
  int resolved = 0;
  int verifiedResolved = 0;
  int totalCitizenReports = 0;
  DateTime? lastUpdatedAt;

  void add(_CanonicalIncidentAccumulator incident) {
    totalIncidents += 1;
    totalCitizenReports += incident.citizenReportCount;
    switch (incident.status) {
      case WasteReportStatus.submitted:
        submitted += 1;
      case WasteReportStatus.underReview:
        underReview += 1;
      case WasteReportStatus.inProgress:
        inProgress += 1;
      case WasteReportStatus.resolved:
        resolved += 1;
        if (incident.isVerifiedResolution) {
          verifiedResolved += 1;
        }
    }
    if (lastUpdatedAt == null || incident.lastUpdatedAt.isAfter(lastUpdatedAt!)) {
      lastUpdatedAt = incident.lastUpdatedAt;
    }
  }
}

int _nonNegInt(Object? raw) {
  final value = (raw as num?)?.toInt() ?? 0;
  return value < 0 ? 0 : value;
}

String? _clean(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}
