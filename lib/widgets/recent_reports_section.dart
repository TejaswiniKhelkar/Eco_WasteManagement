import 'package:flutter/material.dart';

import '../models/waste_report.dart';
import '../services/location_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../utils/report_formatters.dart';
import '../screens/waste_report_details_screen.dart';
import 'design_system/design_system.dart';
import 'reports/waste_report_badges.dart';
import 'section_header.dart';

/// Displays up to three recent waste reports from [reportService] on Home,
/// updating automatically when reports are submitted or modified.
class RecentReportsSection extends StatefulWidget {
  const RecentReportsSection({
    super.key,
    required this.reportService,
    required this.onViewAllTap,
    this.locationService = const GeolocatorLocationService(),
  });

  final WasteReportService? reportService;
  final VoidCallback onViewAllTap;
  final LocationService locationService;

  @override
  State<RecentReportsSection> createState() => _RecentReportsSectionState();
}

class _RecentReportsSectionState extends State<RecentReportsSection> {
  List<WasteReport> _recentReports = const [];
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    widget.reportService?.changes.addListener(_onServiceChanged);
    _loadRecentReports();
  }

  @override
  void didUpdateWidget(covariant RecentReportsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reportService != widget.reportService) {
      oldWidget.reportService?.changes.removeListener(_onServiceChanged);
      widget.reportService?.changes.addListener(_onServiceChanged);
      _loadRecentReports();
    }
  }

  @override
  void dispose() {
    widget.reportService?.changes.removeListener(_onServiceChanged);
    super.dispose();
  }

  void _onServiceChanged() {
    _loadRecentReports();
  }

  Future<void> _loadRecentReports() async {
    final service = widget.reportService;
    if (service == null) {
      if (!mounted) return;
      setState(() {
        _recentReports = const [];
        _isLoading = false;
        _errorMessage = null;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final reports = await service.fetchReports();
      if (!mounted) return;
      setState(() {
        _recentReports = reports.take(3).toList(growable: false);
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not load recent reports.';
        _isLoading = false;
      });
    }
  }

  void _openReportDetails(WasteReport report) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WasteReportDetailsScreen(
          report: report,
          reportService: widget.reportService,
          locationService: widget.locationService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Recent Reports',
          badgeText:
              _recentReports.isNotEmpty ? '${_recentReports.length} latest' : null,
          subtitle: 'Latest community waste submissions and tracking status',
          actionLabel: 'View All',
          onActionTap: widget.onViewAllTap,
        ),
        const SizedBox(height: 14),
        if (_isLoading)
          const _RecentReportsLoadingView()
        else if (_errorMessage != null)
          _RecentReportsErrorView(
            message: _errorMessage!,
            onRetry: _loadRecentReports,
          )
        else if (_recentReports.isEmpty)
          const _RecentReportsEmptyView()
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 720) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < _recentReports.length; i++) ...[
                        if (i > 0) const SizedBox(width: 14),
                        Expanded(
                          child: _RecentReportCard(
                            report: _recentReports[i],
                            onTap: () => _openReportDetails(_recentReports[i]),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }

              return Column(
                children: [
                  for (var i = 0; i < _recentReports.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _RecentReportCard(
                      report: _recentReports[i],
                      onTap: () => _openReportDetails(_recentReports[i]),
                    ),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }
}

class _RecentReportCard extends StatelessWidget {
  const _RecentReportCard({
    required this.report,
    required this.onTap,
  });

  final WasteReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return EcoLayeredCard(
      onTap: onTap,
      borderRadius: AppRadii.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    WasteCategoryBadge(category: report.category),
                    WasteReportStatusBadge(status: report.status),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                report.locationLabel ?? 'Reported Waste Spot',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                report.description.isNotEmpty
                    ? report.description
                    : 'No description provided.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.mintGlow,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: Border.all(color: AppColors.subtleDivider),
            ),
            child: Row(
              children: [
                Text(
                  report.id,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.deepForest,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ReportFormatters.formatDateTime(report.reportedAt),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: AppColors.primaryGreen,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentReportsLoadingView extends StatelessWidget {
  const _RecentReportsLoadingView();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        2,
        (index) => Padding(
          padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
          child: EcoLayeredCard(
            borderRadius: AppRadii.lg,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.mintSurface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 12,
                        width: 150,
                        decoration: BoxDecoration(
                          color: AppColors.mintSurface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 10,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.scaffoldBackground,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentReportsEmptyView extends StatelessWidget {
  const _RecentReportsEmptyView();

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      borderRadius: AppRadii.lg,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.mintSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.assignment_outlined,
              color: AppColors.primaryGreen,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No reports yet',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Your submitted waste reports and live collection updates will appear here.',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentReportsErrorView extends StatelessWidget {
  const _RecentReportsErrorView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      borderRadius: AppRadii.lg,
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.alertCoral),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
