import 'package:flutter/material.dart';

import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../../utils/report_formatters.dart';
import 'waste_report_badges.dart';

enum _TimelineStepState {
  completed,
  current,
  upcoming,
}

class _TimelineStage {
  const _TimelineStage({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.state,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final _TimelineStepState state;
}

/// Visual 4-stage status timeline for a waste report:
/// Submitted -> Under Review -> In Progress -> Resolved.
class ReportStatusTimeline extends StatelessWidget {
  const ReportStatusTimeline({
    super.key,
    required this.status,
    required this.reportedAt,
  });

  final WasteReportStatus status;
  final DateTime reportedAt;

  _TimelineStepState _stateForIndex(int stageIndex) {
    final currentIndex = switch (status) {
      WasteReportStatus.submitted => 0,
      WasteReportStatus.underReview => 1,
      WasteReportStatus.inProgress => 2,
      WasteReportStatus.resolved => 3,
    };

    if (status == WasteReportStatus.resolved) {
      return _TimelineStepState.completed;
    }
    if (stageIndex < currentIndex) {
      return _TimelineStepState.completed;
    }
    if (stageIndex == currentIndex) {
      return _TimelineStepState.current;
    }
    return _TimelineStepState.upcoming;
  }

  List<_TimelineStage> _buildStages() {
    final submittedLabel =
        'Logged on ${ReportFormatters.formatDateTime(reportedAt)}';

    final submittedState = _stateForIndex(0);
    final underReviewState = _stateForIndex(1);
    final inProgressState = _stateForIndex(2);
    final resolvedState = _stateForIndex(3);

    return <_TimelineStage>[
      _TimelineStage(
        title: 'Submitted',
        subtitle: submittedLabel,
        icon: Icons.upload_file_rounded,
        state: submittedState,
      ),
      _TimelineStage(
        title: 'Under Review',
        subtitle: switch (underReviewState) {
          _TimelineStepState.completed => 'Location and category verified',
          _TimelineStepState.current => 'Reviewing report details',
          _TimelineStepState.upcoming => 'Queued for review',
        },
        icon: Icons.fact_check_outlined,
        state: underReviewState,
      ),
      _TimelineStage(
        title: 'In Progress',
        subtitle: switch (inProgressState) {
          _TimelineStepState.completed => 'Cleanup action completed',
          _TimelineStepState.current => 'Cleanup response underway',
          _TimelineStepState.upcoming => 'Scheduled after review',
        },
        icon: Icons.cleaning_services_outlined,
        state: inProgressState,
      ),
      _TimelineStage(
        title: 'Resolved',
        subtitle: switch (resolvedState) {
          _TimelineStepState.completed => 'Spot marked clean and closed',
          _TimelineStepState.current => 'Final verification',
          _TimelineStepState.upcoming => 'Pending completion',
        },
        icon: Icons.verified_rounded,
        state: resolvedState,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final stages = _buildStages();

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
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Status Timeline', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Track report progress through each stage',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              WasteReportStatusBadge(status: status),
            ],
          ),
          const SizedBox(height: 18),
          for (var i = 0; i < stages.length; i++)
            _TimelineRow(
              stage: stages[i],
              isLast: i == stages.length - 1,
            ),
        ],
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.stage,
    required this.isLast,
  });

  final _TimelineStage stage;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final isCompleted = stage.state == _TimelineStepState.completed;
    final isCurrent = stage.state == _TimelineStepState.current;
    final isActive = isCompleted || isCurrent;

    final nodeColor = isCompleted
        ? AppColors.primaryGreen
        : isCurrent
            ? AppColors.mintSurface
            : AppColors.scaffoldBackground;

    final borderColor = isCompleted
        ? AppColors.primaryGreen
        : isCurrent
            ? AppColors.primaryGreen
            : AppColors.subtleDivider;

    final iconColor = isCompleted
        ? Colors.white
        : isCurrent
            ? AppColors.primaryGreen
            : AppColors.textMuted;

    final lineColor =
        isCompleted ? AppColors.primaryGreen : AppColors.subtleDivider;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: nodeColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: borderColor,
                      width: isCurrent ? 2 : 1.5,
                    ),
                  ),
                  child: Icon(
                    isCompleted ? Icons.check_rounded : stage.icon,
                    size: 16,
                    color: iconColor,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: lineColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 2 : 18, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          stage.title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight:
                                isActive ? FontWeight.w700 : FontWeight.w600,
                            color: isActive
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                      if (isCurrent) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.mintSurface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Current',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.deepForest,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    stage.subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isActive
                          ? AppColors.textSecondary
                          : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
