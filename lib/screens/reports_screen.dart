import 'package:flutter/material.dart';

import '../models/waste_report.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../widgets/reports/report_state_views.dart';
import '../widgets/reports/waste_report_details_card.dart';
import '../widgets/reports/waste_report_list_card.dart';
import 'report_waste_screen.dart';

/// Screen listing community waste reports with status filtering and details view.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({
    super.key,
    required this.onViewReportOnMap,
    this.reportService = const SampleWasteReportService(),
  });

  final ValueChanged<WasteReport> onViewReportOnMap;
  final WasteReportService reportService;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<WasteReport> _reports = const [];
  bool _isLoading = true;
  String? _errorMessage;
  WasteReportStatus? _selectedStatus;

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports({WasteReportStatus? status}) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fetched = await widget.reportService.fetchReports(
        statusFilter: status,
      );
      if (!mounted) return;
      setState(() {
        _reports = fetched;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load waste reports right now.';
      });
    }
  }

  void _selectStatus(WasteReportStatus? status) {
    setState(() {
      _selectedStatus = status;
    });
    _loadReports(status: status);
  }

  void _openCreateReport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ReportWasteScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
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
                                      'Track reported spots and resolution progress.',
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
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            child: Row(
                              children: [
                                _StatusFilterPill(
                                  label: 'All',
                                  isSelected: _selectedStatus == null,
                                  onTap: () => _selectStatus(null),
                                ),
                                for (final status in WasteReportStatus.values) ...[
                                  const SizedBox(width: 8),
                                  _StatusFilterPill(
                                    label: status.label,
                                    isSelected: _selectedStatus == status,
                                    onTap: () => _selectStatus(
                                      _selectedStatus == status ? null : status,
                                    ),
                                  ),
                                ],
                              ],
                            ),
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
    );
  }

  Widget _buildBody(double horizontalPadding, double availableWidth) {
    if (_isLoading) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: const ReportStatusStateCard(
          icon: Icons.assignment_outlined,
          title: 'Loading Waste Reports',
          message: 'Fetching neighborhood reports and status updates...',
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
          onAction: () => _loadReports(status: _selectedStatus),
        ),
      );
    }

    if (_reports.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: ReportStatusStateCard(
          icon: Icons.inbox_outlined,
          title: 'No Reports Found',
          message: _selectedStatus == null
              ? 'No waste reports have been logged in this area yet.'
              : 'No ${_selectedStatus!.label.toLowerCase()} reports right now.',
          actionLabel: _selectedStatus != null ? 'Show All Reports' : null,
          onAction: _selectedStatus != null ? () => _selectStatus(null) : null,
        ),
      );
    }

    if (availableWidth >= 720) {
      final crossAxisCount = availableWidth >= 1020 ? 3 : 2;
      final rowCount = (_reports.length / crossAxisCount).ceil();
      return ListView.separated(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          4,
          horizontalPadding,
          24,
        ),
        itemCount: rowCount,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (context, rowIndex) {
          final start = rowIndex * crossAxisCount;
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var col = 0; col < crossAxisCount; col++) ...[
                  if (col > 0) const SizedBox(width: 14),
                  Expanded(
                    child: start + col < _reports.length
                        ? WasteReportListCard(
                            report: _reports[start + col],
                            onTap: () => showWasteReportDetailsSheet(
                              context,
                              _reports[start + col],
                              onViewOnMap: () => widget.onViewReportOnMap(
                                _reports[start + col],
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          );
        },
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        4,
        horizontalPadding,
        24,
      ),
      itemCount: _reports.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final report = _reports[index];
        return WasteReportListCard(
          report: report,
          onTap: () => showWasteReportDetailsSheet(
            context,
            report,
            onViewOnMap: () => widget.onViewReportOnMap(report),
          ),
        );
      },
    );
  }
}

class _StatusFilterPill extends StatelessWidget {
  const _StatusFilterPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.primaryGreen : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? AppColors.primaryGreen
                  : AppColors.subtleDivider,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
