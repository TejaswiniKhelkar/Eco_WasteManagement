import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import 'report_waste_models.dart';
import 'waste_report.dart';

/// Geographic bounding box representing the visible map viewport.
@immutable
class MapBoundingBox {
  const MapBoundingBox({
    required this.minLat,
    required this.minLon,
    required this.maxLat,
    required this.maxLon,
  });

  final double minLat;
  final double minLon;
  final double maxLat;
  final double maxLon;

  bool get isValid =>
      minLat.isFinite &&
      minLon.isFinite &&
      maxLat.isFinite &&
      maxLon.isFinite &&
      minLat >= -90.0 &&
      maxLat <= 90.0 &&
      minLon >= -180.0 &&
      maxLon <= 180.0 &&
      minLat <= maxLat &&
      minLon <= maxLon;

  double get latSpan => (maxLat - minLat).abs();
  double get lonSpan => (maxLon - minLon).abs();
  double get centerLat => (minLat + maxLat) / 2.0;
  double get centerLon => (minLon + maxLon) / 2.0;

  bool contains(double latitude, double longitude) {
    if (!isValid || !latitude.isFinite || !longitude.isFinite) return false;
    return latitude >= minLat &&
        latitude <= maxLat &&
        longitude >= minLon &&
        longitude <= maxLon;
  }

  /// Determines whether the viewport shifted or zoomed enough (`>= 10%` of span)
  /// to warrant a fresh viewport fetch.
  bool hasMeaningfulShiftFrom(MapBoundingBox? previous) {
    if (previous == null || !previous.isValid || !isValid) return true;
    final latShift = (centerLat - previous.centerLat).abs();
    final lonShift = (centerLon - previous.centerLon).abs();
    final latSpanDelta = (latSpan - previous.latSpan).abs();
    final lonSpanDelta = (lonSpan - previous.lonSpan).abs();

    return latShift >= (previous.latSpan * 0.12) ||
        lonShift >= (previous.lonSpan * 0.12) ||
        latSpanDelta >= (previous.latSpan * 0.15) ||
        lonSpanDelta >= (previous.lonSpan * 0.15);
  }
}

/// Active status filter state matching only statuses supported by both
/// `public.report_status` (`submitted`, `under_review`, `in_progress`,
/// `resolved`) and [WasteReportStatus].
@immutable
class MapStatusFilter {
  const MapStatusFilter({
    this.status,
    this.includeResolved = true,
  });

  const MapStatusFilter.all()
      : status = null,
        includeResolved = true;

  const MapStatusFilter.activeOnly()
      : status = null,
        includeResolved = false;

  const MapStatusFilter.specific(WasteReportStatus this.status)
      : includeResolved = true;

  final WasteReportStatus? status;
  final bool includeResolved;

  String get chipLabel {
    if (status != null) return 'Status: ${status!.label}';
    if (!includeResolved) return 'Status: Active Only';
    return 'Status: All';
  }

  bool get isDefault => status == null && includeResolved;

  bool matches(WasteReportStatus candidate) {
    if (status != null) return candidate == status;
    if (!includeResolved && candidate == WasteReportStatus.resolved) {
      return false;
    }
    return true;
  }

  @override
  bool operator ==(Object other) {
    return other is MapStatusFilter &&
        other.status == status &&
        other.includeResolved == includeResolved;
  }

  @override
  int get hashCode => Object.hash(status, includeResolved);
}

/// Privacy-safe canonical waste incident item rendered on the map.
///
/// Never holds reporter email, phone number, reporter user ID, or private
/// authority/team assignments.
@immutable
class WasteIncidentMarkerItem {
  const WasteIncidentMarkerItem({
    required this.id,
    required this.category,
    required this.status,
    required this.latitude,
    required this.longitude,
    required this.reportCount,
    this.addressText,
    this.wardId,
    this.reportedAt,
    this.updatedAt,
    this.linkedReport,
  });

  final String id;
  final WasteCategory category;
  final WasteReportStatus status;
  final double latitude;
  final double longitude;
  final int reportCount;
  final String? addressText;
  final String? wardId;
  final DateTime? reportedAt;
  final DateTime? updatedAt;

  /// Optional non-sensitive report reference when backed by local/owned report.
  final WasteReport? linkedReport;

  LatLng get latLng => LatLng(latitude, longitude);

  bool get isResolved => status == WasteReportStatus.resolved;

  bool get hasValidCoordinates =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90.0 &&
      latitude <= 90.0 &&
      longitude >= -180.0 &&
      longitude <= 180.0;

  /// Parses an RPC row strictly from non-PII canonical incident columns,
  /// ignoring any unexpected personal or internal assignment keys.
  factory WasteIncidentMarkerItem.fromRpcJson(Map<String, dynamic> json) {
    final categoryKey = json['primary_category'] as String?;
    final category = WasteCategory.values.firstWhere(
      (c) => c.apiKey == categoryKey,
      orElse: () => WasteCategory.other,
    );
    final status = WasteReportStatus.fromApiKey(json['status'] as String?);
    final rawCount = (json['report_count'] as num?)?.toInt() ?? 1;

    return WasteIncidentMarkerItem(
      id: (json['id'] as String? ?? '').trim(),
      category: category,
      status: status,
      latitude: (json['latitude'] as num?)?.toDouble() ?? double.nan,
      longitude: (json['longitude'] as num?)?.toDouble() ?? double.nan,
      reportCount: rawCount < 1 ? 1 : rawCount,
      addressText: _cleanNonEmpty(json['address_text'] as String?),
      wardId: _cleanNonEmpty(json['ward_id'] as String?),
      reportedAt: DateTime.tryParse(
        json['reported_at'] as String? ?? json['created_at'] as String? ?? '',
      ),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
    );
  }

  /// Creates a canonical map item from a local/owned [WasteReport] while
  /// excluding reporter user IDs from the public map representation.
  factory WasteIncidentMarkerItem.fromWasteReport(WasteReport report) {
    final sanitizedReport = WasteReport(
      id: report.id,
      category: report.category,
      description: report.description,
      imagePath: report.imagePath,
      imageBytes: report.imageBytes,
      latitude: report.latitude,
      longitude: report.longitude,
      reportedAt: report.reportedAt,
      status: report.status,
      locationLabel: report.locationLabel,
      incidentId: report.incidentId,
      reporterId: null,
      areaId: report.areaId,
      updatedAt: report.updatedAt,
    );
    return WasteIncidentMarkerItem(
      id: report.incidentId ?? report.id,
      category: report.category,
      status: report.status,
      latitude: report.latitude,
      longitude: report.longitude,
      reportCount: 1,
      addressText: _cleanNonEmpty(report.locationLabel),
      wardId: _cleanNonEmpty(report.areaId),
      reportedAt: report.reportedAt,
      updatedAt: report.updatedAt,
      linkedReport: sanitizedReport,
    );
  }

  /// Returns a privacy-safe [WasteReport] for displaying details without
  /// exposing reporter PII or fabricating fake municipal data.
  WasteReport toDetailsReport() {
    if (linkedReport != null) {
      return linkedReport!;
    }
    return WasteReport(
      id: id,
      incidentId: id,
      category: category,
      description: reportCount > 1
          ? 'Canonical waste incident consolidating $reportCount citizen reports.'
          : 'Reported community waste incident.',
      latitude: latitude,
      longitude: longitude,
      reportedAt: reportedAt ?? updatedAt ?? DateTime.now(),
      updatedAt: updatedAt,
      status: status,
      locationLabel: addressText,
      areaId: wardId,
    );
  }

  static String? _cleanNonEmpty(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// Paginated viewport response wrapper.
@immutable
class MapViewportResult {
  const MapViewportResult({
    required this.incidents,
    required this.hasMore,
    required this.isSupabaseBacked,
  });

  final List<WasteIncidentMarkerItem> incidents;
  final bool hasMore;
  final bool isSupabaseBacked;
}

/// Pure helper filtering, validating, deduplicating by canonical `incidentId`,
/// and paginating incidents within a viewport.
abstract final class ViewportIncidentFilterEngine {
  static MapViewportResult buildViewportResult(
    Iterable<WasteReport> reports, {
    required MapBoundingBox bounds,
    WasteCategory? category,
    MapStatusFilter statusFilter = const MapStatusFilter.all(),
    int limit = 200,
    int offset = 0,
  }) {
    if (!bounds.isValid) {
      return const MapViewportResult(
        incidents: [],
        hasMore: false,
        isSupabaseBacked: false,
      );
    }

    final safeLimit = limit.clamp(1, 500);
    final safeOffset = offset < 0 ? 0 : offset;

    final byCanonicalId = <String, WasteIncidentMarkerItem>{};
    for (final report in reports) {
      final candidate = WasteIncidentMarkerItem.fromWasteReport(report);
      if (!candidate.hasValidCoordinates) continue;
      if (!bounds.contains(candidate.latitude, candidate.longitude)) continue;
      if (category != null && candidate.category != category) continue;
      if (!statusFilter.matches(candidate.status)) continue;

      final canonicalKey = candidate.id;
      final existing = byCanonicalId[canonicalKey];
      if (existing == null) {
        byCanonicalId[canonicalKey] = candidate;
      } else {
        byCanonicalId[canonicalKey] = WasteIncidentMarkerItem(
          id: existing.id,
          category: existing.category,
          status: existing.status,
          latitude: existing.latitude,
          longitude: existing.longitude,
          reportCount: existing.reportCount + 1,
          addressText: existing.addressText ?? candidate.addressText,
          wardId: existing.wardId ?? candidate.wardId,
          reportedAt: existing.reportedAt ?? candidate.reportedAt,
          updatedAt: existing.updatedAt ?? candidate.updatedAt,
          linkedReport: existing.linkedReport ?? candidate.linkedReport,
        );
      }
    }

    final sorted = byCanonicalId.values.toList(growable: false)
      ..sort((a, b) {
        final timeA = a.reportedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final timeB = b.reportedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final byDate = timeB.compareTo(timeA);
        if (byDate != 0) return byDate;
        return a.id.compareTo(b.id);
      });

    if (safeOffset >= sorted.length) {
      return const MapViewportResult(
        incidents: [],
        hasMore: false,
        isSupabaseBacked: false,
      );
    }

    final end = (safeOffset + safeLimit).clamp(safeOffset, sorted.length);
    final page = sorted.sublist(safeOffset, end);
    return MapViewportResult(
      incidents: List<WasteIncidentMarkerItem>.unmodifiable(page),
      hasMore: end < sorted.length,
      isSupabaseBacked: false,
    );
  }
}
