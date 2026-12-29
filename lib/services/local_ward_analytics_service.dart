import '../models/ward_analytics_models.dart';
import 'ward_analytics_service.dart';
import 'waste_report_service.dart';

/// Local [WasteReportService]-backed implementation used when Supabase is not
/// configured or in offline/demo unit environments.
///
/// Strictly avoids inventing ward IDs or boundaries when [wards] is empty;
/// any local reports without an assigned [wardId] remain safely accounted for
/// under [UnassignedWardSummary] when requested.
class LocalWardAnalyticsService implements WardAnalyticsService {
  const LocalWardAnalyticsService({
    required this.reportService,
    this.wards = const [],
    this.verifiedIncidentIds = const {},
  });

  final WasteReportService reportService;
  final List<WardDescriptor> wards;
  final Set<String> verifiedIncidentIds;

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

    final reports = await reportService.fetchReports();
    return WardAggregationEngine.aggregateLocalReports(
      reports: reports,
      wards: wards,
      verifiedIncidentIds: verifiedIncidentIds,
      query: query,
    );
  }
}
