import 'package:flutter/foundation.dart';

import 'ward_analytics_models.dart';
import 'waste_report.dart';

/// Confidence classification based strictly on observed canonical sample size.
enum CleanlinessConfidence {
  insufficient('Insufficient Data'),
  low('Low Confidence'),
  moderate('Moderate Confidence'),
  high('High Confidence');

  const CleanlinessConfidence(this.label);

  final String label;
}

/// Time aggregation buckets supported by the Trends section & RPC `0010`.
enum TrendGranularity {
  daily('daily', 'Daily'),
  weekly('weekly', 'Weekly'),
  monthly('monthly', 'Monthly');

  const TrendGranularity(this.apiKey, this.label);

  final String apiKey;
  final String label;
}

/// Sort fields available on the Ward-wise Comparison list.
enum WardSortField {
  incidentCount('Incident Count'),
  resolutionRate('Verified Resolution Rate'),
  cleanlinessIndex('Operational Cleanliness Index'),
  wardName('Ward Name');

  const WardSortField(this.label);

  final String label;
}

/// Bounded date window presets matching backend RPC filters.
enum DashboardDatePreset {
  last7Days('7D', Duration(days: 7)),
  last30Days('30D', Duration(days: 30)),
  last90Days('90D', Duration(days: 90)),
  allHistory('All', null);

  const DashboardDatePreset(this.shortLabel, this.duration);

  final String shortLabel;
  final Duration? duration;

  DateTime? resolveSince(DateTime referenceNow) {
    final d = duration;
    return d == null ? null : referenceNow.subtract(d);
  }
}

/// Defensible ward cleanliness evaluation keeping Verified Resolution Rate
/// separate from Cleanliness Index and guarding insufficient sample sizes.
@immutable
class WardCleanlinessIndicator {
  const WardCleanlinessIndicator({
    required this.summary,
    required this.cleanlinessScore,
    required this.verifiedResolutionRatePercent,
    required this.confidence,
    required this.hasSufficientDataForScore,
  });

  final WardAggregationSummary summary;

  /// Operational Cleanliness Index (`0..100`) derived from verified cleanup
  /// completion (`50%`), active backlog clearance (`35%`), and resolution
  /// verification integrity (`15%`). Reflects incident resolution and
  /// verification performance rather than a direct physical survey. Returns
  /// `null` (`Insufficient Data`) when sample size < 5, timestamps are missing,
  /// or counts are negative/inconsistent.
  final double? cleanlinessScore;

  /// Verified Resolution Rate (`verifiedResolved / totalIncidents * 100`).
  /// Null when sample size < 3.
  final double? verifiedResolutionRatePercent;

  final CleanlinessConfidence confidence;
  final bool hasSufficientDataForScore;

  String get statusHeadline {
    final score = cleanlinessScore;
    if (score == null) return 'Insufficient Data';
    if (score >= 80) return 'Strong Condition';
    if (score >= 60) return 'Moderate Condition';
    return 'Needs Attention';
  }
}

/// Platform- or jurisdiction-wide summary derived from permitted wards plus
/// optional unassigned-ward incident accounting.
@immutable
class OverallCleanlinessSummary {
  const OverallCleanlinessSummary({
    required this.totalIncidents,
    required this.submittedIncidents,
    required this.underReviewIncidents,
    required this.inProgressIncidents,
    required this.resolvedIncidents,
    required this.verifiedResolvedIncidents,
    required this.totalCitizenReports,
    required this.unassignedIncidents,
    required this.unassignedCitizenReports,
    required this.totalWards,
    required this.wardsWithSufficientData,
    required this.wardsWithBoundaries,
    required this.confidence,
    this.cleanlinessScore,
    this.verifiedResolutionRatePercent,
    this.assignedWardCoveragePercent,
  });

  final int totalIncidents;
  final int submittedIncidents;
  final int underReviewIncidents;
  final int inProgressIncidents;
  final int resolvedIncidents;
  final int verifiedResolvedIncidents;
  final int totalCitizenReports;
  final int unassignedIncidents;
  final int unassignedCitizenReports;
  final int totalWards;
  final int wardsWithSufficientData;
  final int wardsWithBoundaries;
  final CleanlinessConfidence confidence;
  final double? cleanlinessScore;
  final double? verifiedResolutionRatePercent;
  final double? assignedWardCoveragePercent;

  int get activeIncidents =>
      submittedIncidents + underReviewIncidents + inProgressIncidents;

  int get unverifiedResolvedIncidents =>
      (resolvedIncidents - verifiedResolvedIncidents)
          .clamp(0, resolvedIncidents);

  int countForStatusFilter(WasteReportStatus? status) {
    if (status == null) return totalIncidents;
    return switch (status) {
      WasteReportStatus.submitted => submittedIncidents,
      WasteReportStatus.underReview => underReviewIncidents,
      WasteReportStatus.inProgress => inProgressIncidents,
      WasteReportStatus.resolved => resolvedIncidents,
    };
  }
}

/// Single time-series bucket comparing canonical reported waste incidents to
/// verified cleanup completions.
@immutable
class CleanlinessTrendPoint {
  const CleanlinessTrendPoint({
    required this.bucketStart,
    required this.reportedIncidents,
    required this.verifiedResolvedIncidents,
    required this.unverifiedResolvedIncidents,
    required this.citizenReportsCount,
  });

  final DateTime bucketStart;
  final int reportedIncidents;
  final int verifiedResolvedIncidents;
  final int unverifiedResolvedIncidents;
  final int citizenReportsCount;

  static CleanlinessTrendPoint? tryFromRpcJson(Map<String, dynamic> json) {
    final parsedDate = DateTime.tryParse(json['bucket_start'] as String? ?? '');
    if (parsedDate == null) return null;

    int nonNeg(Object? raw) {
      final value = (raw as num?)?.toInt() ?? 0;
      return value < 0 ? 0 : value;
    }

    final reported = nonNeg(json['reported_incidents']);
    final verified = nonNeg(json['verified_resolved_incidents']);
    final unverified = nonNeg(json['unverified_resolved_incidents']);
    final reports = nonNeg(json['citizen_reports_count']);

    return CleanlinessTrendPoint(
      bucketStart: parsedDate.toLocal(),
      reportedIncidents: reported,
      verifiedResolvedIncidents: verified,
      unverifiedResolvedIncidents: unverified,
      citizenReportsCount: reports < reported ? reported : reports,
    );
  }
}

/// Operational Cleanliness Index methodology calculator:
/// - Never treats Verified Resolution Rate (`verifiedResolved / total`) as
///   Operational Cleanliness Index.
/// - Never awards verification integrity points when `resolvedIncidents <= 0`
///   or `verifiedResolvedIncidents <= 0`.
/// - Returns `null` (`"Insufficient Data"`) when canonical incidents `< 5`,
///   activity timestamps are missing, or counts are negative/inconsistent.
///   `Index = 50 * (verifiedResolved / total) + 35 * (1 - active / total) + 15 * verificationIntegrity`.
abstract final class CleanlinessIndicatorCalculator {
  static const int minIncidentsForCleanlinessScore = 5;
  static const int minIncidentsForModerateConfidence = 15;
  static const int minIncidentsForHighConfidence = 40;

  static bool hasConsistentCounts({
    required int totalIncidents,
    required int activeIncidents,
    required int resolvedIncidents,
    required int verifiedResolvedIncidents,
  }) {
    if (totalIncidents < 0 ||
        activeIncidents < 0 ||
        resolvedIncidents < 0 ||
        verifiedResolvedIncidents < 0) {
      return false;
    }
    if (activeIncidents > totalIncidents ||
        resolvedIncidents > totalIncidents ||
        verifiedResolvedIncidents > resolvedIncidents ||
        activeIncidents + resolvedIncidents != totalIncidents) {
      return false;
    }
    return true;
  }

  static bool _hasValidWardBreakdown(WardAggregationSummary ward) {
    if (ward.submittedIncidents < 0 ||
        ward.underReviewIncidents < 0 ||
        ward.inProgressIncidents < 0 ||
        ward.totalCitizenReports < 0) {
      return false;
    }
    return hasConsistentCounts(
      totalIncidents: ward.totalIncidents,
      activeIncidents: ward.activeIncidents,
      resolvedIncidents: ward.resolvedIncidents,
      verifiedResolvedIncidents: ward.verifiedResolvedIncidents,
    );
  }

  /// Computes Verification Integrity in `[0.0, 1.0]`.
  ///
  /// Returns `0.0` when [resolvedIncidents] <= 0 or [verifiedResolvedIncidents]
  /// <= 0 so zero resolved incidents or missing verification evidence never
  /// award free verification points.
  static double computeVerificationIntegrity({
    required int resolvedIncidents,
    required int verifiedResolvedIncidents,
  }) {
    if (resolvedIncidents <= 0 || verifiedResolvedIncidents <= 0) {
      return 0.0;
    }
    return (verifiedResolvedIncidents / resolvedIncidents).clamp(0.0, 1.0);
  }

  static CleanlinessConfidence confidenceForSample({
    required int totalIncidents,
    required bool hasTimestamp,
    bool hasValidData = true,
  }) {
    if (!hasValidData ||
        totalIncidents < minIncidentsForCleanlinessScore ||
        !hasTimestamp) {
      return CleanlinessConfidence.insufficient;
    }
    if (totalIncidents >= minIncidentsForHighConfidence) {
      return CleanlinessConfidence.high;
    }
    if (totalIncidents >= minIncidentsForModerateConfidence) {
      return CleanlinessConfidence.moderate;
    }
    return CleanlinessConfidence.low;
  }

  static double? computeCleanlinessIndex({
    required int totalIncidents,
    required int activeIncidents,
    required int resolvedIncidents,
    required int verifiedResolvedIncidents,
    required bool hasTimestamp,
  }) {
    if (totalIncidents <= 0 ||
        totalIncidents < minIncidentsForCleanlinessScore ||
        !hasTimestamp) {
      return null;
    }

    if (!hasConsistentCounts(
      totalIncidents: totalIncidents,
      activeIncidents: activeIncidents,
      resolvedIncidents: resolvedIncidents,
      verifiedResolvedIncidents: verifiedResolvedIncidents,
    )) {
      return null;
    }

    final verifiedRatio =
        (verifiedResolvedIncidents / totalIncidents).clamp(0.0, 1.0);
    final activeClearanceRatio =
        (1.0 - (activeIncidents / totalIncidents)).clamp(0.0, 1.0);
    final integrityRatio = computeVerificationIntegrity(
      resolvedIncidents: resolvedIncidents,
      verifiedResolvedIncidents: verifiedResolvedIncidents,
    );

    final weighted = (0.50 * verifiedRatio) +
        (0.35 * activeClearanceRatio) +
        (0.15 * integrityRatio);
    return (weighted * 100.0).clamp(0.0, 100.0);
  }

  static WardCleanlinessIndicator evaluateWard(WardAggregationSummary ward) {
    final validData = _hasValidWardBreakdown(ward);
    final confidence = confidenceForSample(
      totalIncidents: ward.totalIncidents,
      hasTimestamp: ward.lastUpdatedAt != null,
      hasValidData: validData,
    );
    final score = validData
        ? computeCleanlinessIndex(
            totalIncidents: ward.totalIncidents,
            activeIncidents: ward.activeIncidents,
            resolvedIncidents: ward.resolvedIncidents,
            verifiedResolvedIncidents: ward.verifiedResolvedIncidents,
            hasTimestamp: ward.lastUpdatedAt != null,
          )
        : null;

    return WardCleanlinessIndicator(
      summary: ward,
      cleanlinessScore: score,
      verifiedResolutionRatePercent:
          validData ? ward.verifiedResolutionRatePercent : null,
      confidence: confidence,
      hasSufficientDataForScore: score != null,
    );
  }

  static OverallCleanlinessSummary evaluateOverall({
    required List<WardAggregationSummary> wards,
    UnassignedWardSummary? unassignedSummary,
  }) {
    var totalIncidents = 0;
    var submitted = 0;
    var underReview = 0;
    var inProgress = 0;
    var resolved = 0;
    var verified = 0;
    var reports = 0;
    var sufficientWards = 0;
    var boundedWards = 0;
    var allWardsConsistent = true;
    DateTime? latestAt;

    for (final w in wards) {
      final wardValid = _hasValidWardBreakdown(w);
      if (!wardValid) {
        allWardsConsistent = false;
      }
      totalIncidents += w.totalIncidents;
      submitted += w.submittedIncidents;
      underReview += w.underReviewIncidents;
      inProgress += w.inProgressIncidents;
      resolved += w.resolvedIncidents;
      verified += w.verifiedResolvedIncidents;
      reports += w.totalCitizenReports;
      if (wardValid &&
          w.totalIncidents >= minIncidentsForCleanlinessScore &&
          w.lastUpdatedAt != null) {
        sufficientWards++;
      }
      if (w.hasBoundary) {
        boundedWards++;
      }
      if (w.lastUpdatedAt != null &&
          (latestAt == null || w.lastUpdatedAt!.isAfter(latestAt))) {
        latestAt = w.lastUpdatedAt;
      }
    }

    final unassignedCount = unassignedSummary?.totalIncidents ?? 0;
    final unassignedReports = unassignedSummary?.totalCitizenReports ?? 0;
    final totalWithUnassigned = totalIncidents + unassignedCount;
    final double? coveragePct = unassignedSummary == null || totalWithUnassigned == 0
        ? (wards.isEmpty ? null : (boundedWards / wards.length) * 100.0)
        : (totalIncidents / totalWithUnassigned) * 100.0;

    final active = submitted + underReview + inProgress;
    final overallValid = allWardsConsistent &&
        hasConsistentCounts(
          totalIncidents: totalIncidents,
          activeIncidents: active,
          resolvedIncidents: resolved,
          verifiedResolvedIncidents: verified,
        );
    final confidence = confidenceForSample(
      totalIncidents: totalIncidents,
      hasTimestamp: latestAt != null,
      hasValidData: overallValid,
    );
    final score = overallValid
        ? computeCleanlinessIndex(
            totalIncidents: totalIncidents,
            activeIncidents: active,
            resolvedIncidents: resolved,
            verifiedResolvedIncidents: verified,
            hasTimestamp: latestAt != null,
          )
        : null;
    final double? resolutionRate = !overallValid ||
            totalIncidents <
                WardAggregationSummary.minIncidentsForReliablePercentage
        ? null
        : (verified.clamp(0, totalIncidents) / totalIncidents) * 100.0;

    return OverallCleanlinessSummary(
      totalIncidents: totalIncidents,
      submittedIncidents: submitted,
      underReviewIncidents: underReview,
      inProgressIncidents: inProgress,
      resolvedIncidents: resolved,
      verifiedResolvedIncidents: verified,
      totalCitizenReports: reports,
      unassignedIncidents: unassignedCount,
      unassignedCitizenReports: unassignedReports,
      totalWards: wards.length,
      wardsWithSufficientData: sufficientWards,
      wardsWithBoundaries: boundedWards,
      confidence: confidence,
      cleanlinessScore: score,
      verifiedResolutionRatePercent: resolutionRate,
      assignedWardCoveragePercent: coveragePct,
    );
  }

  static List<WardCleanlinessIndicator> sortIndicators(
    Iterable<WardCleanlinessIndicator> items, {
    required WardSortField sortBy,
    bool descending = true,
  }) {
    final sorted = items.toList(growable: false)
      ..sort((a, b) {
        int cmp;
        switch (sortBy) {
          case WardSortField.incidentCount:
            cmp = a.summary.totalIncidents.compareTo(b.summary.totalIncidents);
            if (descending) cmp = -cmp;
          case WardSortField.resolutionRate:
            cmp = _compareNullableDouble(
              a.verifiedResolutionRatePercent,
              b.verifiedResolutionRatePercent,
              descending: descending,
            );
          case WardSortField.cleanlinessIndex:
            cmp = _compareNullableDouble(
              a.cleanlinessScore,
              b.cleanlinessScore,
              descending: descending,
            );
          case WardSortField.wardName:
            cmp = a.summary.wardName.compareTo(b.summary.wardName);
            if (descending) cmp = -cmp;
        }
        if (cmp != 0) return cmp;
        return a.summary.wardName.compareTo(b.summary.wardName);
      });
    return List<WardCleanlinessIndicator>.unmodifiable(sorted);
  }

  static int _compareNullableDouble(
    double? a,
    double? b, {
    required bool descending,
  }) {
    // Always keep wards with real data ahead of Insufficient Data wards.
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return descending ? b.compareTo(a) : a.compareTo(b);
  }
}
