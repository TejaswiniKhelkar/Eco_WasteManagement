import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../models/waste_report.dart';
import '../../models/waste_report_query.dart';
import '../../theme/app_theme.dart';
import '../../utils/report_formatters.dart';

/// Reusable sort, category, date, status, and clear-filter controls bar.
class ReportFilterControls extends StatelessWidget {
  const ReportFilterControls({
    super.key,
    required this.query,
    required this.onToggleSort,
    required this.onStatusSelected,
    required this.onCategorySelected,
    required this.onDatePresetSelected,
    required this.onClearFilters,
  });

  final WasteReportQuery query;
  final VoidCallback onToggleSort;
  final ValueChanged<WasteReportStatus?> onStatusSelected;
  final ValueChanged<WasteCategory?> onCategorySelected;
  final ValueChanged<ReportDatePreset> onDatePresetSelected;
  final VoidCallback onClearFilters;

  String _dateLabel() {
    if (query.datePreset == ReportDatePreset.custom &&
        query.customDateRange != null) {
      final range = query.customDateRange!;
      return '${ReportFormatters.formatShortDate(range.start)} - '
          '${ReportFormatters.formatShortDate(range.end)}';
    }
    return query.datePreset.label;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              _ActionPill(
                icon: query.sortOrder == ReportSortOrder.newestFirst
                    ? Icons.south_rounded
                    : Icons.north_rounded,
                label: query.sortOrder.shortLabel,
                isActive: query.sortOrder == ReportSortOrder.oldestFirst,
                onTap: onToggleSort,
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'Filter by waste category',
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                onSelected: (value) {
                  if (value == 'all') {
                    onCategorySelected(null);
                    return;
                  }
                  final selected = WasteCategory.values.firstWhere(
                    (c) => c.apiKey == value,
                  );
                  onCategorySelected(selected);
                },
                itemBuilder: (context) => [
                  const PopupMenuItem<String>(
                    value: 'all',
                    child: Text('All Categories'),
                  ),
                  for (final category in WasteCategory.values)
                    PopupMenuItem<String>(
                      value: category.apiKey,
                      child: Row(
                        children: [
                          Icon(
                            category.icon,
                            size: 17,
                            color: AppColors.primaryGreen,
                          ),
                          const SizedBox(width: 8),
                          Text(category.label),
                        ],
                      ),
                    ),
                ],
                child: _ActionPillContent(
                  icon: Icons.category_outlined,
                  label: query.category?.label ?? 'All Categories',
                  isActive: query.category != null,
                  hasDropdownArrow: true,
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<ReportDatePreset>(
                tooltip: 'Filter by date',
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                onSelected: onDatePresetSelected,
                itemBuilder: (context) => [
                  for (final preset in ReportDatePreset.values)
                    PopupMenuItem<ReportDatePreset>(
                      value: preset,
                      child: Text(preset.label),
                    ),
                ],
                child: _ActionPillContent(
                  icon: Icons.calendar_today_rounded,
                  label: _dateLabel(),
                  isActive: query.hasDateFilter,
                  hasDropdownArrow: true,
                ),
              ),
              if (query.hasActiveFilters) ...[
                const SizedBox(width: 8),
                _ActionPill(
                  icon: Icons.filter_alt_off_rounded,
                  label: 'Clear Filters',
                  isActive: true,
                  isDestructiveTint: true,
                  onTap: onClearFilters,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            children: [
              _StatusFilterPill(
                label: 'All',
                isSelected: query.status == null,
                onTap: () => onStatusSelected(null),
              ),
              for (final status in WasteReportStatus.values) ...[
                const SizedBox(width: 8),
                _StatusFilterPill(
                  label: status.label,
                  isSelected: query.status == status,
                  onTap: () => onStatusSelected(
                    query.status == status ? null : status,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
    this.isDestructiveTint = false,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;
  final bool isDestructiveTint;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: _ActionPillContent(
          icon: icon,
          label: label,
          isActive: isActive,
          isDestructiveTint: isDestructiveTint,
        ),
      ),
    );
  }
}

class _ActionPillContent extends StatelessWidget {
  const _ActionPillContent({
    required this.icon,
    required this.label,
    required this.isActive,
    this.hasDropdownArrow = false,
    this.isDestructiveTint = false,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final bool hasDropdownArrow;
  final bool isDestructiveTint;

  @override
  Widget build(BuildContext context) {
    final background = isDestructiveTint
        ? AppColors.alertCoralBg
        : isActive
            ? AppColors.mintSurface
            : Colors.white;
    final foreground = isDestructiveTint
        ? AppColors.alertCoral
        : isActive
            ? AppColors.deepForest
            : AppColors.textSecondary;
    final borderColor = isDestructiveTint
        ? AppColors.alertCoral.withValues(alpha: 0.3)
        : isActive
            ? AppColors.softMintBorder
            : AppColors.subtleDivider;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 15,
            color: isDestructiveTint
                ? AppColors.alertCoral
                : isActive
                    ? AppColors.primaryGreen
                    : AppColors.textMuted,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
          if (hasDropdownArrow) ...[
            const SizedBox(width: 3),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: foreground,
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusFilterPill extends StatelessWidget {
  const _StatusFilterPill({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.primaryGreen : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? AppColors.primaryGreen
                  : AppColors.subtleDivider,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
