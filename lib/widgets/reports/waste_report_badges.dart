import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../models/waste_report.dart';
import '../../utils/waste_report_styles.dart';

/// Color-coded pill displaying a waste report category.
class WasteCategoryBadge extends StatelessWidget {
  const WasteCategoryBadge({
    super.key,
    required this.category,
  });

  final WasteCategory category;

  @override
  Widget build(BuildContext context) {
    final foreground = WasteReportStyles.categoryColor(category);
    final background = WasteReportStyles.categoryTint(category);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(category.icon, size: 14, color: foreground),
          const SizedBox(width: 5),
          Text(
            category.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Semantic pill displaying the current resolution status of a waste report.
class WasteReportStatusBadge extends StatelessWidget {
  const WasteReportStatusBadge({
    super.key,
    required this.status,
  });

  final WasteReportStatus status;

  @override
  Widget build(BuildContext context) {
    final style = WasteReportStyles.statusStyle(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 13.5, color: style.foreground),
          const SizedBox(width: 5),
          Text(
            style.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: style.foreground,
            ),
          ),
        ],
      ),
    );
  }
}
