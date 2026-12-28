import 'package:flutter/material.dart';

import '../models/report_waste_models.dart';
import '../models/waste_report.dart';
import '../theme/app_theme.dart';

@immutable
class StatusVisualStyle {
  const StatusVisualStyle({
    required this.label,
    required this.foreground,
    required this.background,
    required this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData icon;
}

/// Visual color and badge mappings for waste categories and report statuses.
abstract final class WasteReportStyles {
  static Color categoryColor(WasteCategory category) {
    return switch (category) {
      WasteCategory.plastic => const Color(0xFF0284C7),
      WasteCategory.paper => const Color(0xFFD97706),
      WasteCategory.organic => AppColors.primaryGreen,
      WasteCategory.eWaste => const Color(0xFF7C3AED),
      WasteCategory.other => const Color(0xFF0F766E),
    };
  }

  static Color categoryTint(WasteCategory category) {
    return switch (category) {
      WasteCategory.plastic => const Color(0xFFE0F2FE),
      WasteCategory.paper => const Color(0xFFFEF3C7),
      WasteCategory.organic => AppColors.mintSurface,
      WasteCategory.eWaste => const Color(0xFFEDE9FE),
      WasteCategory.other => const Color(0xFFCCFBF1),
    };
  }

  static StatusVisualStyle statusStyle(WasteReportStatus status) {
    return switch (status) {
      WasteReportStatus.submitted => const StatusVisualStyle(
          label: 'Submitted',
          foreground: AppColors.warningAmber,
          background: AppColors.warningAmberBg,
          icon: Icons.upload_file_rounded,
        ),
      WasteReportStatus.underReview => const StatusVisualStyle(
          label: 'Under Review',
          foreground: Color(0xFF0284C7),
          background: Color(0xFFE0F2FE),
          icon: Icons.fact_check_outlined,
        ),
      WasteReportStatus.inProgress => const StatusVisualStyle(
          label: 'In Progress',
          foreground: AppColors.infoTeal,
          background: AppColors.infoTealBg,
          icon: Icons.autorenew_rounded,
        ),
      WasteReportStatus.resolved => const StatusVisualStyle(
          label: 'Resolved',
          foreground: AppColors.deepForest,
          background: AppColors.mintSurface,
          icon: Icons.check_circle_rounded,
        ),
    };
  }
}
