import 'package:flutter/material.dart';

import '../../models/cleanliness_dashboard_models.dart';
import '../../models/ward_analytics_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Displays sortable ward-level incident & cleanliness comparison cards with
/// honest Insufficient Data badges and map drill-down triggers.
class WardComparisonListCard extends StatelessWidget {
  const WardComparisonListCard({
    super.key,
    required this.wards,
    required this.sortField,
    required this.sortDescending,
    required this.onSortFieldChanged,
    required this.onToggleSortDirection,
    required this.onExploreWardOnMap,
    this.selectedWardId,
    this.onSelectWard,
  });

  final List<WardCleanlinessIndicator> wards;
  final WardSortField sortField;
  final bool sortDescending;
  final ValueChanged<WardSortField> onSortFieldChanged;
  final VoidCallback onToggleSortDirection;
  final ValueChanged<WardAggregationSummary> onExploreWardOnMap;
  final String? selectedWardId;
  final ValueChanged<String?>? onSelectWard;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      key: const ValueKey('ward_comparison_list_card'),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 480;
              final header = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ward-wise Comparison',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${wards.length} authorized ${wards.length == 1 ? 'ward' : 'wards'} ranked by ${sortField.label.toLowerCase()}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              );

              final sortControls = Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 200),
                    child: DropdownButtonHideUnderline(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.mintSurface,
                          borderRadius: BorderRadius.circular(AppRadii.sm),
                          border: Border.all(color: AppColors.softMintBorder),
                        ),
                        child: DropdownButton<WardSortField>(
                          key: const ValueKey('ward_sort_dropdown'),
                          value: sortField,
                          isExpanded: true,
                          isDense: true,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.deepForest,
                          ),
                          items: [
                            for (final field in WardSortField.values)
                              DropdownMenuItem(
                                value: field,
                                child: Text(
                                  field.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) onSortFieldChanged(value);
                          },
                        ),
                      ),
                    ),
                  ),
                  IconButton.outlined(
                    key: const ValueKey('ward_sort_direction_button'),
                    tooltip: sortDescending
                        ? 'Sorted descending (tap for ascending)'
                        : 'Sorted ascending (tap for descending)',
                    onPressed: onToggleSortDirection,
                    icon: Icon(
                      sortDescending
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      size: 18,
                    ),
                    style: IconButton.styleFrom(
                      minimumSize: const Size(36, 36),
                      padding: EdgeInsets.zero,
                    ),
                  ),
                ],
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    header,
                    const SizedBox(height: AppSpacing.sm),
                    sortControls,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: header),
                  const SizedBox(width: AppSpacing.sm),
                  sortControls,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          if (wards.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                'No ward records available for the current filters.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: wards.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final indicator = wards[index];
                final w = indicator.summary;
                final isSelected = selectedWardId == w.wardId;
                return _WardRowCard(
                  indicator: indicator,
                  isSelected: isSelected,
                  onTap: onSelectWard == null
                      ? null
                      : () => onSelectWard!(isSelected ? null : w.wardId),
                  onExploreMap: () => onExploreWardOnMap(w),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _WardRowCard extends StatelessWidget {
  const _WardRowCard({
    required this.indicator,
    required this.isSelected,
    required this.onExploreMap,
    this.onTap,
  });

  final WardCleanlinessIndicator indicator;
  final bool isSelected;
  final VoidCallback onExploreMap;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final w = indicator.summary;
    final rate = indicator.verifiedResolutionRatePercent;
    final score = indicator.cleanlinessScore;

    return Container(
      key: ValueKey('ward_card_${w.wardId}'),
      decoration: BoxDecoration(
        color: isSelected ? AppColors.mintSurface : AppColors.mintGlow,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: isSelected ? AppColors.primaryGreen : AppColors.subtleDivider,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                w.wardName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            if (w.wardCode != null && w.wardCode!.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                '(${w.wardCode})',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (w.localitySubtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            w.localitySubtitle!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusBadge(
                    label: score == null
                        ? 'Insufficient Data'
                        : 'Op. Index ${score.toStringAsFixed(0)}/100',
                    bg: score == null
                        ? const Color(0xFFE2E8F0)
                        : AppColors.softMint,
                    fg: score == null
                        ? AppColors.textSecondary
                        : AppColors.deepForest,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: 6,
                children: [
                  _StatChip(label: 'Canonical Incidents', value: '${w.totalIncidents}'),
                  _StatChip(label: 'Active', value: '${w.activeIncidents}'),
                  _StatChip(
                    label: 'Verified',
                    value: '${w.verifiedResolvedIncidents}',
                  ),
                  _StatChip(
                    label: 'Citizen Reports',
                    value: '${w.totalCitizenReports}',
                  ),
                  _StatChip(
                    label: 'Verified Res. Rate',
                    value: rate == null
                        ? 'Insufficient Data'
                        : '${rate.toStringAsFixed(0)}%',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          w.hasBoundary
                              ? Icons.pentagon_outlined
                              : Icons.place_outlined,
                          size: 14,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          w.hasBoundary ? 'Polygon mapped' : 'No ward boundary',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    TextButton.icon(
                      key: ValueKey('ward_map_btn_${w.wardId}'),
                      onPressed: onExploreMap,
                      icon: const Icon(Icons.map_outlined, size: 16),
                      label: const Text('Explore on Map'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$label: $value',
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: AppColors.textPrimary,
      ),
    );
  }
}
