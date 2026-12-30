import 'dart:async';

import 'package:flutter/material.dart';

import '../models/notification_models.dart';
import '../models/report_waste_models.dart';
import '../models/waste_report.dart';
import '../models/waste_report_query.dart';
import '../services/notification_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../widgets/reports/report_filter_controls.dart';
import '../widgets/reports/report_search_bar.dart';
import '../widgets/reports/report_state_views.dart';
import '../widgets/reports/waste_report_list_card.dart';
import 'report_waste_screen.dart';
import 'waste_report_details_screen.dart';

/// Screen displaying waste report history with dynamic search, combined
/// status/category/date filters, sorting, and details navigation.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({
    super.key,
    required this.onViewReportOnMap,
    this.reportService,
    this.referenceDate,
    this.notificationService,
  });

  final ValueChanged<WasteReport> onViewReportOnMap;
  final WasteReportService? reportService;
  final DateTime? referenceDate;
  final NotificationService? notificationService;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late final WasteReportService _reportService;
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<IncidentRealtimeEvent>? _realtimeSub;

  WasteReportQuery _query = const WasteReportQuery();
  List<WasteReport> _reports = const [];
  bool _isLoading = true;
  String? _errorMessage;
  int _requestSequence = 0;

  @override
  void initState() {
    super.initState();
    _reportService = widget.reportService ?? SampleWasteReportService();
    _reportService.changes.addListener(_onReportsChanged);
    _realtimeSub = widget.notificationService?.incidentUpdates.listen((_) {
      if (mounted) _loadReports();
    });
    _loadReports();
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _reportService.changes.removeListener(_onReportsChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onReportsChanged() {
    _loadReports();
  }

  Future<void> _loadReports() async {
    final requestId = ++_requestSequence;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fetched = await _reportService.queryReports(
        _query,
        referenceDate: widget.referenceDate,
      );
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _reports = fetched;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load waste reports right now.';
      });
    }
  }

  void _applyQuery(WasteReportQuery nextQuery) {
    setState(() {
      _query = nextQuery;
    });
    _loadReports();
  }

  void _onSearchChanged(String value) {
    _applyQuery(_query.copyWith(searchQuery: value));
  }

  void _clearSearch() {
    _searchController.clear();
    _applyQuery(_query.copyWith(searchQuery: ''));
  }

  void _toggleSortOrder() {
    _applyQuery(_query.copyWith(sortOrder: _query.sortOrder.toggled));
  }

  void _selectStatus(WasteReportStatus? status) {
    _applyQuery(
      status == null
          ? _query.copyWith(clearStatus: true)
          : _query.copyWith(status: status),
    );
  }

  void _selectCategory(WasteCategory? category) {
    _applyQuery(
      category == null
          ? _query.copyWith(clearCategory: true)
          : _query.copyWith(category: category),
    );
  }

  Future<void> _selectDatePreset(ReportDatePreset preset) async {
    if (preset == ReportDatePreset.custom) {
      final now = (widget.referenceDate ?? DateTime.now()).toLocal();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024, 1, 1),
        lastDate: DateTime(2030, 12, 31),
        initialDateRange: _query.customDateRange ??
            DateTimeRange(
              start: DateTime(now.year, now.month, now.day)
                  .subtract(const Duration(days: 6)),
              end: DateTime(now.year, now.month, now.day),
            ),
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: Theme.of(context).colorScheme.copyWith(
                    primary: AppColors.primaryGreen,
                    onPrimary: Colors.white,
                    primaryContainer: AppColors.mintSurface,
                    onPrimaryContainer: AppColors.deepForest,
                  ),
            ),
            child: child!,
          );
        },
      );

      if (!mounted || picked == null) return;
      _applyQuery(
        _query.copyWith(
          datePreset: ReportDatePreset.custom,
          customDateRange: picked,
        ),
      );
      return;
    }

    _applyQuery(
      _query.copyWith(
        datePreset: preset,
        clearCustomDateRange: true,
      ),
    );
  }

  void _clearAllFilters() {
    _searchController.clear();
    _applyQuery(_query.cleared());
  }

  void _openCreateReport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReportWasteScreen(
          reportService: _reportService,
        ),
      ),
    );
  }

  void _openReportDetails(WasteReport report) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (detailsContext) => WasteReportDetailsScreen(
          report: report,
          reportService: _reportService,
          onOpenOnMap: (selected) {
            Navigator.of(detailsContext).pop();
            widget.onViewReportOnMap(selected);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Material(
      type: MaterialType.transparency,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFECF8F1),
              AppColors.scaffoldBackground,
              AppColors.scaffoldBackground,
            ],
            stops: [0.0, 0.25, 1.0],
          ),
        ),
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth >= 600 ? 28.0 : 20.0;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        16,
                        horizontalPadding,
                        12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Waste Reports',
                                      style: textTheme.headlineMedium,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      _isLoading
                                          ? 'Loading report history...'
                                          : '${_reports.length} ${_reports.length == 1 ? 'report' : 'reports'} in history',
                                      style: textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              FilledButton.icon(
                                onPressed: _openCreateReport,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primaryGreen,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(Icons.add_rounded, size: 19),
                                label: const Text(
                                  'New Report',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          ReportSearchBar(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            onClear: _clearSearch,
                          ),
                          const SizedBox(height: 10),
                          ReportFilterControls(
                            query: _query,
                            onToggleSort: _toggleSortOrder,
                            onStatusSelected: _selectStatus,
                            onCategorySelected: _selectCategory,
                            onDatePresetSelected: _selectDatePreset,
                            onClearFilters: _clearAllFilters,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _buildBody(horizontalPadding, constraints.maxWidth),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      ),
    );
  }

  Widget _buildBody(double horizontalPadding, double availableWidth) {
    if (_isLoading) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: const ReportStatusStateCard(
          icon: Icons.assignment_outlined,
          title: 'Loading Waste Reports',
          message: 'Fetching neighborhood report history and status updates...',
          isLoading: true,
        ),
      );
    }

    if (_errorMessage != null) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: ReportStatusStateCard(
          icon: Icons.error_outline_rounded,
          title: 'Unable to Load Reports',
          message: _errorMessage!,
          isError: true,
          actionLabel: 'Retry',
          onAction: _loadReports,
        ),
      );
    }

    if (_reports.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: ReportStatusStateCard(
          icon: Icons.inbox_outlined,
          title: 'No Reports Found',
          message: _query.hasActiveFilters
              ? 'No waste reports match your active search or filters.'
              : 'No waste reports have been logged in this area yet.',
          actionLabel: _query.hasActiveFilters ? 'Clear Filters' : null,
          onAction: _query.hasActiveFilters ? _clearAllFilters : null,
        ),
      );
    }

    if (availableWidth >= 720) {
      final crossAxisCount = availableWidth >= 1020 ? 3 : 2;
      final rowCount = (_reports.length / crossAxisCount).ceil();
      return ListView.builder(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          4,
          horizontalPadding,
          24,
        ),
        itemCount: rowCount,
        itemBuilder: (context, rowIndex) {
          final start = rowIndex * crossAxisCount;
          final isLastRow = rowIndex == rowCount - 1;
          return Padding(
            padding: EdgeInsets.only(bottom: isLastRow ? 0 : 14),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < crossAxisCount; col++) ...[
                    if (col > 0) const SizedBox(width: 14),
                    Expanded(
                      child: start + col < _reports.length
                          ? WasteReportListCard(
                              report: _reports[start + col],
                              onTap: () => _openReportDetails(
                                _reports[start + col],
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    }

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        4,
        horizontalPadding,
        24,
      ),
      itemCount: _reports.length,
      itemBuilder: (context, index) {
        final report = _reports[index];
        final isLast = index == _reports.length - 1;
        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
          child: WasteReportListCard(
            report: report,
            onTap: () => _openReportDetails(report),
          ),
        );
      },
    );
  }
}
