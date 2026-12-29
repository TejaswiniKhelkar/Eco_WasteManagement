import 'package:flutter/material.dart';

import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../../utils/waste_report_styles.dart';

/// Color-coded circular pin marker representing a canonical waste incident on
/// the map, differentiating status visually while preserving category colors.
class WasteMapMarker extends StatelessWidget {
  const WasteMapMarker({
    super.key,
    required this.report,
    required this.isSelected,
    required this.onTap,
    this.reportCount = 1,
  });

  final WasteReport report;
  final bool isSelected;
  final VoidCallback onTap;

  /// Number of citizen reports consolidated into this canonical incident.
  final int reportCount;

  @override
  Widget build(BuildContext context) {
    final categoryColor = WasteReportStyles.categoryColor(report.category);
    final statusStyle = WasteReportStyles.statusStyle(report.status);
    final isResolved = report.status == WasteReportStatus.resolved;
    final pinColor =
        isResolved ? categoryColor.withValues(alpha: 0.80) : categoryColor;

    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: reportCount > 1
            ? '${report.category.label} (${report.status.label}, $reportCount reports): ${report.locationLabel ?? report.id}'
            : '${report.category.label} (${report.status.label}): ${report.locationLabel ?? report.id}',
        child: AnimatedScale(
          scale: isSelected ? 1.16 : 1.0,
          duration: const Duration(milliseconds: 160),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: pinColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected
                            ? AppColors.deepForest
                            : (isResolved
                                ? AppColors.mintSurface
                                : Colors.white),
                        width: isSelected ? 3.2 : 2.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: pinColor.withValues(
                            alpha: isResolved ? 0.25 : 0.42,
                          ),
                          blurRadius: isSelected ? 12 : 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(
                      report.category.icon,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    transform: Matrix4.translationValues(0, -3, 0),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.deepForest : pinColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ],
              ),
              Positioned(
                right: -3,
                top: -3,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                  padding: reportCount > 1
                      ? const EdgeInsets.symmetric(horizontal: 4, vertical: 1)
                      : const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: statusStyle.foreground,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: Center(
                    child: reportCount > 1
                        ? Text(
                            '$reportCount',
                            style: const TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              height: 1.1,
                            ),
                          )
                        : Icon(
                            statusStyle.icon,
                            size: 9,
                            color: Colors.white,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
