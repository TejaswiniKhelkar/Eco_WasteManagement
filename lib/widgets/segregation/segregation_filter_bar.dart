import 'package:flutter/material.dart';

import '../../models/segregation_guide.dart';
import '../../theme/app_theme.dart';

/// Reusable horizontal category filter bar for waste segregation guidance.
class SegregationFilterBar extends StatelessWidget {
  const SegregationFilterBar({
    super.key,
    required this.query,
    required this.onCategorySelected,
    required this.onClearFilters,
  });

  final SegregationGuideQuery query;
  final ValueChanged<SegregationCategory?> onCategorySelected;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _CategoryFilterPill(
            label: 'All',
            isSelected: query.category == null,
            accentColor: AppColors.primaryGreen,
            onTap: () => onCategorySelected(null),
          ),
          for (final category in SegregationCategory.values) ...[
            const SizedBox(width: 8),
            _CategoryFilterPill(
              label: category.label,
              isSelected: query.category == category,
              accentColor: category.accentColor,
              onTap: () => onCategorySelected(
                query.category == category ? null : category,
              ),
            ),
          ],
          if (query.hasActiveFilters) ...[
            const SizedBox(width: 8),
            Material(
              color: AppColors.alertCoralBg,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: onClearFilters,
                borderRadius: BorderRadius.circular(999),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.filter_alt_off_rounded,
                        size: 14,
                        color: AppColors.alertCoral,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Clear',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.alertCoral,
                        ),
                      ),
                    ],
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

class _CategoryFilterPill extends StatelessWidget {
  const _CategoryFilterPill({
    required this.label,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? accentColor : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected ? accentColor : AppColors.subtleDivider,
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
