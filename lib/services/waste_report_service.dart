import '../data/sample_waste_reports.dart';
import '../models/report_waste_models.dart';
import '../models/waste_report.dart';

/// Abstraction for fetching and filtering waste reports.
///
/// Designed so remote API or local database implementations can replace
/// [SampleWasteReportService] without modifying UI widgets.
abstract interface class WasteReportService {
  Future<List<WasteReport>> fetchReports({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  });
}

/// Sample-data implementation of [WasteReportService] for UI development.
class SampleWasteReportService implements WasteReportService {
  const SampleWasteReportService({
    this.seedReports,
  });

  final List<WasteReport>? seedReports;

  @override
  Future<List<WasteReport>> fetchReports({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) async {
    final source = seedReports ?? SampleWasteReports.items;

    final filtered = source.where((report) {
      if (categoryFilter != null && report.category != categoryFilter) {
        return false;
      }
      if (statusFilter != null && report.status != statusFilter) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.reportedAt.compareTo(a.reportedAt));

    return List<WasteReport>.unmodifiable(filtered);
  }
}
