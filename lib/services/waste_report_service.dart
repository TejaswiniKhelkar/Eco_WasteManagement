import 'package:flutter/foundation.dart';

import '../data/sample_waste_reports.dart';
import '../models/report_waste_models.dart';
import '../models/waste_report.dart';
import '../models/waste_report_query.dart';
import '../utils/waste_report_filter.dart';

/// Abstraction for fetching, querying, and updating waste report statuses.
///
/// Designed so remote API or local database implementations can replace
/// [SampleWasteReportService] without modifying UI widgets.
abstract interface class WasteReportService {
  /// Emits notifications when reports or their statuses are modified.
  ValueListenable<int> get changes;

  Future<List<WasteReport>> fetchReports({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  });

  Future<List<WasteReport>> queryReports(
    WasteReportQuery query, {
    DateTime? referenceDate,
  });

  Future<WasteReport?> fetchReportById(String id);

  Future<WasteReport> submitReport(WasteReportDraft draft);

  Future<WasteReport> updateReportStatus({
    required String reportId,
    required WasteReportStatus status,
  });
}

/// Sample-data implementation of [WasteReportService] backed by an in-memory
/// copy of [SampleWasteReports.items] so submissions and status updates
/// propagate cleanly across screens until Supabase is connected.
class SampleWasteReportService implements WasteReportService {
  SampleWasteReportService({
    List<WasteReport>? seedReports,
  }) : _reports = List<WasteReport>.from(
          seedReports ?? SampleWasteReports.items,
        );

  final List<WasteReport> _reports;
  final ValueNotifier<int> _changes = ValueNotifier<int>(0);
  int _nextSequenceNumber = 1043;

  @override
  ValueListenable<int> get changes => _changes;

  @override
  Future<List<WasteReport>> fetchReports({
    WasteCategory? categoryFilter,
    WasteReportStatus? statusFilter,
  }) {
    return queryReports(
      WasteReportQuery(
        category: categoryFilter,
        status: statusFilter,
      ),
    );
  }

  @override
  Future<List<WasteReport>> queryReports(
    WasteReportQuery query, {
    DateTime? referenceDate,
  }) async {
    return WasteReportFilterEngine.apply(
      _reports,
      query,
      referenceDate: referenceDate,
    );
  }

  @override
  Future<WasteReport?> fetchReportById(String id) async {
    for (final report in _reports) {
      if (report.id == id) {
        return report;
      }
    }
    return null;
  }

  @override
  Future<WasteReport> submitReport(WasteReportDraft draft) async {
    final photo = draft.photo;
    final coordinates = draft.coordinates;
    if (photo == null || coordinates == null) {
      throw ArgumentError(
        'Both photo evidence and GPS coordinates are required to submit.',
      );
    }

    final reportId = _generateUniqueId();
    final created = WasteReport(
      id: reportId,
      category: draft.category,
      description: draft.description.trim(),
      imagePath: photo.localPath ?? photo.fileName,
      imageBytes: photo.previewBytes,
      latitude: coordinates.latitude,
      longitude: coordinates.longitude,
      reportedAt: DateTime.now(),
      status: WasteReportStatus.submitted,
      locationLabel: coordinates.address ?? coordinates.areaLabel,
      areaId: draft.wardId,
    );

    _reports.insert(0, created);
    _changes.value++;
    return created;
  }

  String _generateUniqueId() {
    var candidate = _nextSequenceNumber;
    while (_reports.any((r) => r.id == 'RPT-$candidate')) {
      candidate++;
    }
    _nextSequenceNumber = candidate + 1;
    return 'RPT-$candidate';
  }

  @override
  Future<WasteReport> updateReportStatus({
    required String reportId,
    required WasteReportStatus status,
  }) async {
    final index = _reports.indexWhere((report) => report.id == reportId);
    if (index == -1) {
      throw StateError('Waste report "$reportId" was not found.');
    }

    final updated = _reports[index].copyWith(status: status);
    _reports[index] = updated;
    _changes.value++;
    return updated;
  }
}
