import 'package:flutter/material.dart';

import '../../models/map_viewport_models.dart';
import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../../utils/waste_report_styles.dart';

/// Bottom sheet allowing citizens to filter map incidents strictly by
/// backend-supported [WasteReportStatus] values or Active Only vs Resolved.
class MapStatusFilterSheet extends StatelessWidget {
  const MapStatusFilterSheet({
    super.key,
    required this.currentFilter,
    required this.onSelectFilter,
  });

  final MapStatusFilter currentFilter;
  final ValueChanged<MapStatusFilter> onSelectFilter;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.subtleDivider,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('Filter by Incident Status', style: textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Show all incidents, unresolved active spots only, or a specific supported lifecycle status.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            _StatusOptionTile(
              icon: Icons.layers_rounded,
              color: AppColors.deepForest,
              title: 'All Statuses',
              subtitle: 'Show both active and resolved waste incidents',
              isSelected: currentFilter == const MapStatusFilter.all(),
              onTap: () => onSelectFilter(const MapStatusFilter.all()),
            ),
            const SizedBox(height: 8),
            _StatusOptionTile(
              icon: Icons.pending_actions_rounded,
              color: AppColors.warningAmber,
              title: 'Active Only',
              subtitle: 'Exclude resolved incidents from the viewport',
              isSelected: currentFilter == const MapStatusFilter.activeOnly(),
              onTap: () => onSelectFilter(const MapStatusFilter.activeOnly()),
            ),
            const SizedBox(height: 12),
            const Divider(color: AppColors.subtleDivider),
            const SizedBox(height: 8),
            for (final status in WasteReportStatus.values) ...[
              _StatusOptionTile(
                icon: WasteReportStyles.statusStyle(status).icon,
                color: WasteReportStyles.statusStyle(status).foreground,
                title: status.label,
                subtitle: _descriptionFor(status),
                isSelected:
                    currentFilter == MapStatusFilter.specific(status),
                onTap: () =>
                    onSelectFilter(MapStatusFilter.specific(status)),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  String _descriptionFor(WasteReportStatus status) {
    return switch (status) {
      WasteReportStatus.submitted => 'Newly reported unresolved incidents',
      WasteReportStatus.underReview => 'Incidents queued or under evaluation',
      WasteReportStatus.inProgress => 'Active cleanup or pending verification',
      WasteReportStatus.resolved => 'Verified completed waste incidents',
    };
  }
}

class _StatusOptionTile extends StatelessWidget {
  const _StatusOptionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? AppColors.mintSurface
          : AppColors.scaffoldBackground,
      borderRadius: BorderRadius.circular(AppRadii.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: isSelected
                  ? AppColors.primaryGreen
                  : AppColors.subtleDivider,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? AppColors.deepForest
                            : AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: AppColors.primaryGreen,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
