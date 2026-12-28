import 'package:flutter/material.dart';

import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../../utils/report_formatters.dart';
import 'waste_report_badges.dart';
import 'waste_report_image.dart';

/// Reusable card displaying full waste report details (used in map marker
/// popups and report details sheets).
class WasteReportDetailsCard extends StatelessWidget {
  const WasteReportDetailsCard({
    super.key,
    required this.report,
    this.onClose,
    this.onCenterMap,
    this.onViewFullDetails,
    this.compact = false,
  });

  final WasteReport report;
  final VoidCallback? onClose;
  final VoidCallback? onCenterMap;
  final VoidCallback? onViewFullDetails;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.all(compact ? 16 : 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    WasteCategoryBadge(category: report.category),
                    WasteReportStatusBadge(status: report.status),
                  ],
                ),
              ),
              if (onClose != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  onPressed: onClose,
                  tooltip: 'Close report details',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  report.locationLabel ?? 'Reported Waste Spot',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                report.id,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            report.description.trim().isNotEmpty
                ? report.description
                : 'No additional description provided.',
            maxLines: compact ? 3 : null,
            overflow: compact ? TextOverflow.ellipsis : null,
            style: textTheme.bodyMedium,
          ),
          if (report.hasImage) ...[
            const SizedBox(height: 12),
            WasteReportImage(
              imagePath: report.imagePath ?? 'captured_photo.jpg',
              imageBytes: report.imageBytes,
              category: report.category,
              height: compact ? 92 : 140,
            ),
          ],
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.scaffoldBackground,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.subtleDivider),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MetadataRow(
                  icon: Icons.location_on_outlined,
                  label: 'GPS Coordinates',
                  value: ReportFormatters.formatCoordinates(
                    report.latitude,
                    report.longitude,
                  ),
                ),
                const SizedBox(height: 6),
                _MetadataRow(
                  icon: Icons.schedule_rounded,
                  label: 'Reported At',
                  value: ReportFormatters.formatDateTime(report.reportedAt),
                ),
              ],
            ),
          ),
          if (onCenterMap != null || onViewFullDetails != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onCenterMap ?? onViewFullDetails,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.deepForest,
                  backgroundColor: AppColors.mintSurface,
                  side: const BorderSide(color: AppColors.softMintBorder),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(
                  onCenterMap != null
                      ? Icons.center_focus_strong_rounded
                      : Icons.open_in_new_rounded,
                  size: 18,
                  color: AppColors.primaryGreen,
                ),
                label: Text(
                  onCenterMap != null ? 'Focus on Map' : 'View Full Details',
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

class _MetadataRow extends StatelessWidget {
  const _MetadataRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.primaryGreen),
        const SizedBox(width: 7),
        Text(
          '$label: ',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Opens a scrollable modal bottom sheet showing full details for [report].
Future<void> showWasteReportDetailsSheet(
  BuildContext context,
  WasteReport report, {
  VoidCallback? onViewOnMap,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: SingleChildScrollView(
            child: WasteReportDetailsCard(
              report: report,
              onClose: () => Navigator.of(sheetContext).pop(),
              onCenterMap: onViewOnMap == null
                  ? null
                  : () {
                      Navigator.of(sheetContext).pop();
                      onViewOnMap();
                    },
            ),
          ),
        ),
      );
    },
  );
}
