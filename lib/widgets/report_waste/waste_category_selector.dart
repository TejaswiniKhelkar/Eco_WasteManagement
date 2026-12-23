import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';

/// Reusable waste category selector supporting Plastic, Paper, Organic, E-waste, and Other.
class WasteCategorySelector extends StatelessWidget {
  const WasteCategorySelector({
    super.key,
    required this.selectedCategory,
    required this.onCategorySelected,
  });

  final WasteCategory selectedCategory;
  final ValueChanged<WasteCategory> onCategorySelected;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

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
          Text('Waste Category', style: textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(
            'Select the primary material found at this spot',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final category in WasteCategory.values)
                _CategoryChipTile(
                  category: category,
                  isSelected: category == selectedCategory,
                  onTap: () => onCategorySelected(category),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryChipTile extends StatelessWidget {
  const _CategoryChipTile({
    required this.category,
    required this.isSelected,
    required this.onTap,
  });

  final WasteCategory category;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? AppColors.mintSurface : AppColors.scaffoldBackground,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? AppColors.primaryGreen
                  : AppColors.subtleDivider,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                category.icon,
                size: 18,
                color: isSelected
                    ? AppColors.deepForest
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                category.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? AppColors.deepForest
                      : AppColors.textPrimary,
                ),
              ),
              if (isSelected) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AppColors.primaryGreen,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
