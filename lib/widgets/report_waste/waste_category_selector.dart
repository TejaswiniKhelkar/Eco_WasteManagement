import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Layered 3D waste category selection cards supporting multi-select and
/// deselection across Plastic, Paper, Organic, E-waste, and Other.
class WasteCategorySelector extends StatelessWidget {
  const WasteCategorySelector({
    super.key,
    required this.selectedCategories,
    required this.onCategoryToggled,
    this.errorMessage,
  });

  final Set<WasteCategory> selectedCategories;
  final ValueChanged<WasteCategory> onCategoryToggled;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasSelection = selectedCategories.isNotEmpty;
    final hasError = errorMessage != null && !hasSelection;
    final headerIcon = hasSelection
        ? selectedCategories.first.icon
        : Icons.category_outlined;

    return EcoLayeredCard(
      borderRadius: AppRadii.xl,
      shadows: AppShadows.layeredCard,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: hasSelection
                      ? AppGradients.forestBadge3d
                      : const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Colors.white, AppColors.mintSurface],
                        ),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(
                    color: hasSelection
                        ? AppColors.emeraldGlow.withValues(alpha: 0.45)
                        : AppColors.softMintBorder,
                  ),
                ),
                child: Icon(
                  headerIcon,
                  size: 20,
                  color: hasSelection ? Colors.white : AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Waste Category', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Select one or more waste types found at this spot',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              EcoGlassSurface(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                tintColor: hasError
                    ? AppColors.warningAmberBg
                    : hasSelection
                        ? AppColors.mintSurface
                        : AppColors.scaffoldBackground,
                borderColor: hasError
                    ? AppColors.warningAmber.withValues(alpha: 0.45)
                    : hasSelection
                        ? AppColors.softMintBorder
                        : AppColors.subtleDivider,
                child: Text(
                  hasSelection
                      ? '${selectedCategories.length} selected'
                      : 'Required',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: hasError
                        ? AppColors.warningAmber
                        : hasSelection
                            ? AppColors.deepForest
                            : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          if (hasError) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.warningAmberBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    size: 17,
                    color: AppColors.warningAmber,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warningAmber,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 340 ? 2 : 1;
              const spacing = 10.0;
              final itemWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final category in WasteCategory.values)
                    SizedBox(
                      width: itemWidth,
                      child: _CategoryOptionCard(
                        category: category,
                        isSelected: selectedCategories.contains(category),
                        onTap: () => onCategoryToggled(category),
                      ),
                    ),
                ],
              );
            },
          ),
          if (selectedCategories.length > 1) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.mintSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.softMintBorder),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.layers_outlined,
                    size: 16,
                    color: AppColors.deepForest,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Multiple categories will be saved as ${selectedCategories.length} compatible reports (1 per category) to match the backend schema.',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.deepForest,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryOptionCard extends StatelessWidget {
  const _CategoryOptionCard({
    required this.category,
    required this.isSelected,
    required this.onTap,
  });

  final WasteCategory category;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : AppMotion.fast;
    final radius = BorderRadius.circular(AppRadii.md);

    return EcoPressScale(
      listenOnly: true,
      child: AnimatedContainer(
        duration: duration,
        curve: AppMotion.standardCurve,
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: isSelected
              ? AppGradients.mintHeroSurface
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, AppColors.scaffoldBackground],
                ),
          border: Border.all(
            color:
                isSelected ? AppColors.primaryGreen : AppColors.subtleDivider,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primaryGreen.withValues(alpha: 0.14),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : [
                  BoxShadow(
                    color: AppColors.deepForest.withValues(alpha: 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.md - 1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isSelected
                      ? AppColors.primaryGreen.withValues(alpha: 0.35)
                      : AppColors.subtleDivider,
                  width: isSelected ? 2.5 : 1.5,
                ),
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: Semantics(
                button: true,
                selected: isSelected,
                label: '${category.label} waste category',
                child: InkWell(
                  onTap: onTap,
                  borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: duration,
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          gradient:
                              isSelected ? AppGradients.forestBadge3d : null,
                          color: isSelected ? null : AppColors.mintSurface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          category.icon,
                          size: 18,
                          color: isSelected
                              ? Colors.white
                              : AppColors.primaryGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          category.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w600,
                            color: isSelected
                                ? AppColors.deepForest
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: duration,
                        child: isSelected
                            ? const Icon(
                                Icons.check_circle_rounded,
                                key: ValueKey<bool>(true),
                                size: 17,
                                color: AppColors.primaryGreen,
                              )
                            : const SizedBox(
                                key: ValueKey<bool>(false),
                                width: 17,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}
