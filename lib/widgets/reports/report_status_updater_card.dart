import 'package:flutter/material.dart';

import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../../utils/waste_report_styles.dart';

/// Reusable card allowing users to update a waste report's lifecycle status
/// with loading and error feedback.
class ReportStatusUpdaterCard extends StatelessWidget {
  const ReportStatusUpdaterCard({
    super.key,
    required this.currentStatus,
    required this.onStatusSelected,
    this.isUpdating = false,
    this.errorMessage,
    this.onRetry,
  });

  final WasteReportStatus currentStatus;
  final ValueChanged<WasteReportStatus> onStatusSelected;
  final bool isUpdating;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final nextStatus = currentStatus.nextStatus;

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
                    Text('Update Status', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      isUpdating
                          ? 'Saving status update...'
                          : 'Select a stage to update report progress',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              if (isUpdating)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: AppColors.primaryGreen,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final status in WasteReportStatus.values)
                _StatusOptionChip(
                  status: status,
                  isSelected: status == currentStatus,
                  isDisabled: isUpdating,
                  onTap: () {
                    if (status != currentStatus) {
                      onStatusSelected(status);
                    }
                  },
                ),
            ],
          ),
          if (errorMessage != null && !isUpdating) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.alertCoralBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 17,
                    color: AppColors.alertCoral,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.alertCoral,
                      ),
                    ),
                  ),
                  if (onRetry != null)
                    TextButton(
                      onPressed: onRetry,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.alertCoral,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Retry',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (nextStatus != null) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: isUpdating ? null : () => onStatusSelected(nextStatus),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.deepForest,
                  backgroundColor: AppColors.mintSurface,
                  side: const BorderSide(color: AppColors.softMintBorder),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: AppColors.primaryGreen,
                ),
                label: Text(
                  'Advance to ${nextStatus.label}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusOptionChip extends StatelessWidget {
  const _StatusOptionChip({
    required this.status,
    required this.isSelected,
    required this.isDisabled,
    required this.onTap,
  });

  final WasteReportStatus status;
  final bool isSelected;
  final bool isDisabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = WasteReportStyles.statusStyle(status);

    return Material(
      color: isSelected ? style.background : AppColors.scaffoldBackground,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: isDisabled ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? style.foreground : AppColors.subtleDivider,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                style.icon,
                size: 15,
                color: isSelected ? style.foreground : AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                status.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? style.foreground : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
