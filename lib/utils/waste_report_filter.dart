import '../models/waste_report.dart';
import '../models/waste_report_query.dart';
import 'report_formatters.dart';

/// Pure business-logic engine for filtering, searching, and sorting [WasteReport]s.
abstract final class WasteReportFilterEngine {
  static List<WasteReport> apply(
    Iterable<WasteReport> reports,
    WasteReportQuery query, {
    DateTime? referenceDate,
  }) {
    final searchTerm = query.normalizedSearchQuery;
    final dateRange = query.resolveDateRange(referenceDate: referenceDate);

    final filtered = reports.where((report) {
      if (query.status != null && report.status != query.status) {
        return false;
      }

      if (query.category != null && report.category != query.category) {
        return false;
      }

      if (dateRange != null) {
        final localDate = report.reportedAt.toLocal();
        if (localDate.isBefore(dateRange.start) ||
            localDate.isAfter(dateRange.end)) {
          return false;
        }
      }

      if (searchTerm.isNotEmpty && !_matchesSearch(report, searchTerm)) {
        return false;
      }

      return true;
    }).toList();

    filtered.sort((a, b) {
      final dateComparison = switch (query.sortOrder) {
        ReportSortOrder.newestFirst => b.reportedAt.compareTo(a.reportedAt),
        ReportSortOrder.oldestFirst => a.reportedAt.compareTo(b.reportedAt),
      };
      if (dateComparison != 0) return dateComparison;
      return a.id.compareTo(b.id);
    });

    return List<WasteReport>.unmodifiable(filtered);
  }

  static bool _matchesSearch(WasteReport report, String searchTerm) {
    final idMatch = report.id.toLowerCase().contains(searchTerm);
    if (idMatch) return true;

    final categoryMatch = report.category.label.toLowerCase().contains(
          searchTerm,
        );
    if (categoryMatch) return true;

    final locationLabel = report.locationLabel?.toLowerCase() ?? '';
    if (locationLabel.contains(searchTerm)) return true;

    final coordinates = ReportFormatters.formatCoordinates(
      report.latitude,
      report.longitude,
    ).toLowerCase();
    return coordinates.contains(searchTerm);
  }
}
