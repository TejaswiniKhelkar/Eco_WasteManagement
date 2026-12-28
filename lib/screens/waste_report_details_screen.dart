import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/waste_report.dart';
import '../services/location_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../utils/report_formatters.dart';
import '../widgets/reports/report_location_details_card.dart';
import '../widgets/reports/report_state_views.dart';
import '../widgets/reports/report_status_timeline.dart';
import '../widgets/reports/report_status_updater_card.dart';
import '../widgets/reports/waste_report_badges.dart';
import '../widgets/reports/waste_report_image.dart';
import 'map_screen.dart';

/// Full-page details view for a single [WasteReport], including evidence photo,
/// metadata, 4-stage status timeline, status updater, GPS coordinates, and map link.
class WasteReportDetailsScreen extends StatefulWidget {
  const WasteReportDetailsScreen({
    super.key,
    this.report,
    this.reportId,
    this.reportService,
    this.locationService = const GeolocatorLocationService(),
    this.mapTileProvider,
    this.onOpenOnMap,
  }) : assert(
          report != null || reportId != null,
          'Either report or reportId must be provided.',
        );

  final WasteReport? report;
  final String? reportId;
  final WasteReportService? reportService;
  final LocationService locationService;
  final TileProvider? mapTileProvider;
  final ValueChanged<WasteReport>? onOpenOnMap;

  @override
  State<WasteReportDetailsScreen> createState() =>
      _WasteReportDetailsScreenState();
}

class _WasteReportDetailsScreenState extends State<WasteReportDetailsScreen> {
  late final WasteReportService _reportService;
  WasteReport? _report;
  bool _isLoading = false;
  String? _errorMessage;
  bool _isUpdatingStatus = false;
  String? _statusUpdateError;
  WasteReportStatus? _lastAttemptedStatus;

  String get _resolvedId => widget.report?.id ?? widget.reportId ?? '';

  @override
  void initState() {
    super.initState();
    _reportService = widget.reportService ?? SampleWasteReportService();
    if (widget.report != null) {
      _report = widget.report;
    } else {
      _loadReport();
    }
  }

  @override
  void didUpdateWidget(covariant WasteReportDetailsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.report != oldWidget.report) {
      if (widget.report != null) {
        setState(() {
          _report = widget.report;
          _isLoading = false;
          _errorMessage = null;
        });
      } else if (widget.reportId != null) {
        _loadReport();
      }
    } else if (widget.report == null && widget.reportId != oldWidget.reportId) {
      _loadReport();
    }
  }

  Future<void> _loadReport() async {
    final targetId = _resolvedId;
    if (targetId.isEmpty) {
      setState(() {
        _report = null;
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
      final fetched = await _reportService.fetchReportById(targetId);
      if (!mounted) return;
      setState(() {
        _report = fetched;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load report details right now.';
      });
    }
  }

  Future<void> _handleUpdateStatus(WasteReportStatus nextStatus) async {
    final current = _report;
    if (current == null || _isUpdatingStatus) return;

    setState(() {
      _isUpdatingStatus = true;
      _statusUpdateError = null;
      _lastAttemptedStatus = nextStatus;
    });

    try {
      final updated = await _reportService.updateReportStatus(
        reportId: current.id,
        status: nextStatus,
      );
      if (!mounted) return;
      setState(() {
        _report = updated;
        _isUpdatingStatus = false;
        _statusUpdateError = null;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Status updated to ${updated.status.label}.'),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isUpdatingStatus = false;
        _statusUpdateError = 'Could not update status. Please retry.';
      });
    }
  }

  void _handleOpenOnMap(WasteReport report) {
    final customHandler = widget.onOpenOnMap;
    if (customHandler != null) {
      customHandler(report);
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text(
              report.locationLabel ?? report.id,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          body: MapScreen(
            focusedReport: report,
            locationService: widget.locationService,
            reportService: _reportService,
            tileProvider: widget.mapTileProvider,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeReport = _report;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: AppColors.scaffoldBackground,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textPrimary,
                size: 20,
              ),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Report Details',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.textPrimary,
              ),
            ),
            if (_resolvedId.isNotEmpty)
              Text(
                _resolvedId,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                ),
              ),
          ],
        ),
        actions: [
          if (activeReport != null)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: WasteReportStatusBadge(status: activeReport.status),
            ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.subtleDivider),
        ),
      ),
      body: SafeArea(
        child: _buildBody(activeReport),
      ),
    );
  }

  Widget _buildBody(WasteReport? activeReport) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: ReportStatusStateCard(
          icon: Icons.assignment_outlined,
          title: 'Loading Report Details',
          message: 'Fetching report information and timeline status...',
          isLoading: true,
        ),
      );
    }

    if (_errorMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: ReportStatusStateCard(
          icon: Icons.error_outline_rounded,
          title: 'Unable to Load Report',
          message: _errorMessage!,
          isError: true,
          actionLabel: 'Retry',
          onAction: _loadReport,
        ),
      );
    }

    if (activeReport == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: ReportStatusStateCard(
          icon: Icons.search_off_rounded,
          title: 'Report Not Found',
          message: _resolvedId.isEmpty
              ? 'No report identifier was provided.'
              : 'No waste report matched ID "$_resolvedId".',
          actionLabel: 'Go Back',
          onAction: () => Navigator.of(context).maybePop(),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth >= 600 ? 28.0 : 20.0;
        final isWideLayout = constraints.maxWidth >= 840;

        final overviewCard = _ReportOverviewCard(report: activeReport);
        final timelineCard = ReportStatusTimeline(
          status: activeReport.status,
          reportedAt: activeReport.reportedAt,
        );
        final statusUpdaterCard = ReportStatusUpdaterCard(
          currentStatus: activeReport.status,
          isUpdating: _isUpdatingStatus,
          errorMessage: _statusUpdateError,
          onStatusSelected: _handleUpdateStatus,
          onRetry: _lastAttemptedStatus == null
              ? null
              : () => _handleUpdateStatus(_lastAttemptedStatus!),
        );
        final locationCard = ReportLocationDetailsCard(
          report: activeReport,
          onOpenOnMap: () => _handleOpenOnMap(activeReport),
        );

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                20,
                horizontalPadding,
                32,
              ),
              child: isWideLayout
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              overviewCard,
                              const SizedBox(height: 16),
                              locationCard,
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              timelineCard,
                              const SizedBox(height: 16),
                              statusUpdaterCard,
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        overviewCard,
                        const SizedBox(height: 16),
                        timelineCard,
                        const SizedBox(height: 16),
                        statusUpdaterCard,
                        const SizedBox(height: 16),
                        locationCard,
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _ReportOverviewCard extends StatelessWidget {
  const _ReportOverviewCard({required this.report});

  final WasteReport report;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (report.hasImage)
            WasteReportImage(
              imagePath: report.imagePath ?? 'captured_photo.jpg',
              imageBytes: report.imageBytes,
              category: report.category,
              height: 188,
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.subtleDivider),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.image_not_supported_outlined,
                    size: 22,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No photo was attached to this report.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                WasteCategoryBadge(category: report.category),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.scaffoldBackground,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.subtleDivider),
                  ),
                  child: Text(
                    'ID: ${report.id}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            report.locationLabel ?? 'Reported Waste Spot',
            style: textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 15,
                color: AppColors.primaryGreen,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ReportFormatters.formatDateTime(report.reportedAt),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.subtleDivider),
          const SizedBox(height: 14),
          const Text(
            'Description',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            report.description.trim().isNotEmpty
                ? report.description
                : 'No additional description provided for this report.',
            style: textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}
