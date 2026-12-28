import 'package:flutter/material.dart';

import 'report_waste_models.dart';
import 'waste_report.dart';

/// Sort direction for waste report history listings.
enum ReportSortOrder {
  newestFirst(label: 'Newest First', shortLabel: 'Newest'),
  oldestFirst(label: 'Oldest First', shortLabel: 'Oldest');

  const ReportSortOrder({
    required this.label,
    required this.shortLabel,
  });

  final String label;
  final String shortLabel;

  ReportSortOrder get toggled => this == ReportSortOrder.newestFirst
      ? ReportSortOrder.oldestFirst
      : ReportSortOrder.newestFirst;
}

/// Supported date filtering presets for report history.
enum ReportDatePreset {
  all(label: 'All Dates'),
  today(label: 'Today'),
  last7Days(label: 'Last 7 Days'),
  last30Days(label: 'Last 30 Days'),
  custom(label: 'Custom Range');

  const ReportDatePreset({required this.label});

  final String label;
}

/// Immutable query parameters for searching, filtering, and sorting reports.
@immutable
class WasteReportQuery {
  const WasteReportQuery({
    this.searchQuery = '',
    this.status,
    this.category,
    this.datePreset = ReportDatePreset.all,
    this.customDateRange,
    this.sortOrder = ReportSortOrder.newestFirst,
  });

  final String searchQuery;
  final WasteReportStatus? status;
  final WasteCategory? category;
  final ReportDatePreset datePreset;
  final DateTimeRange? customDateRange;
  final ReportSortOrder sortOrder;

  String get normalizedSearchQuery => searchQuery.trim().toLowerCase();

  bool get hasSearch => normalizedSearchQuery.isNotEmpty;

  bool get hasDateFilter =>
      datePreset != ReportDatePreset.all &&
      (datePreset != ReportDatePreset.custom || customDateRange != null);

  bool get hasActiveFilters =>
      hasSearch || status != null || category != null || hasDateFilter;

  int get activeFilterCount {
    var count = 0;
    if (hasSearch) count++;
    if (status != null) count++;
    if (category != null) count++;
    if (hasDateFilter) count++;
    return count;
  }

  /// Resolves the inclusive calendar [DateTimeRange] for the active date filter.
  DateTimeRange? resolveDateRange({DateTime? referenceDate}) {
    if (!hasDateFilter) return null;

    final now = (referenceDate ?? DateTime.now()).toLocal();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);

    switch (datePreset) {
      case ReportDatePreset.all:
        return null;
      case ReportDatePreset.today:
        return DateTimeRange(start: todayStart, end: todayEnd);
      case ReportDatePreset.last7Days:
        return DateTimeRange(
          start: todayStart.subtract(const Duration(days: 6)),
          end: todayEnd,
        );
      case ReportDatePreset.last30Days:
        return DateTimeRange(
          start: todayStart.subtract(const Duration(days: 29)),
          end: todayEnd,
        );
      case ReportDatePreset.custom:
        final range = customDateRange;
        if (range == null) return null;
        final rawStart = DateTime(
          range.start.year,
          range.start.month,
          range.start.day,
        );
        final rawEnd = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
          23,
          59,
          59,
          999,
        );
        if (rawStart.isAfter(rawEnd)) {
          return DateTimeRange(
            start: DateTime(range.end.year, range.end.month, range.end.day),
            end: DateTime(
              range.start.year,
              range.start.month,
              range.start.day,
              23,
              59,
              59,
              999,
            ),
          );
        }
        return DateTimeRange(start: rawStart, end: rawEnd);
    }
  }

  WasteReportQuery copyWith({
    String? searchQuery,
    WasteReportStatus? status,
    bool clearStatus = false,
    WasteCategory? category,
    bool clearCategory = false,
    ReportDatePreset? datePreset,
    DateTimeRange? customDateRange,
    bool clearCustomDateRange = false,
    ReportSortOrder? sortOrder,
  }) {
    return WasteReportQuery(
      searchQuery: searchQuery ?? this.searchQuery,
      status: clearStatus ? null : (status ?? this.status),
      category: clearCategory ? null : (category ?? this.category),
      datePreset: datePreset ?? this.datePreset,
      customDateRange: clearCustomDateRange
          ? null
          : (customDateRange ?? this.customDateRange),
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  WasteReportQuery cleared() {
    return WasteReportQuery(sortOrder: sortOrder);
  }
}
