import 'package:flutter/material.dart';

import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../../utils/waste_report_styles.dart';

/// Color-coded circular pin marker representing a waste report on the map.
class WasteMapMarker extends StatelessWidget {
  const WasteMapMarker({
    super.key,
    required this.report,
    required this.isSelected,
    required this.onTap,
  });

  final WasteReport report;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final markerColor = WasteReportStyles.categoryColor(report.category);

    return GestureDetector(
      onTap: onTap,
      child: Tooltip(
        message: '${report.category.label}: ${report.locationLabel ?? report.id}',
        child: AnimatedScale(
          scale: isSelected ? 1.16 : 1.0,
          duration: const Duration(milliseconds: 160),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: markerColor,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? AppColors.deepForest : Colors.white,
                    width: isSelected ? 3.2 : 2.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: markerColor.withValues(alpha: 0.42),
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
                  color: isSelected ? AppColors.deepForest : markerColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
