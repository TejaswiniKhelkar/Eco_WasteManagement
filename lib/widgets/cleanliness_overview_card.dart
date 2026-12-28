import 'package:flutter/material.dart';

import '../models/home_models.dart';
import '../theme/app_theme.dart';
import 'design_system/design_system.dart';

/// 3D-inspired hero card summarizing neighborhood cleanliness status with an
/// animated circular gauge and honest data-pending fallback when unavailable.
class CleanlinessOverviewCard extends StatelessWidget {
  const CleanlinessOverviewCard({
    super.key,
    required this.overview,
  });

  final CleanlinessOverview overview;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      gradient: AppGradients.layeredSurface,
      borderRadius: AppRadii.xl,
      shadows: AppShadows.elevatedHero,
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 330;
          final hasScore = overview.hasVerifiedScore;

          return Padding(
            padding: EdgeInsets.all(isCompact ? 14 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          EcoGlassSurface(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            tintColor: hasScore
                                ? AppColors.mintSurface
                                : AppColors.scaffoldBackground,
                            borderColor: hasScore
                                ? AppColors.softMintBorder
                                : AppColors.subtleDivider,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  hasScore
                                      ? Icons.trending_up_rounded
                                      : Icons.info_outline_rounded,
                                  size: 13.5,
                                  color: hasScore
                                      ? AppColors.primaryGreen
                                      : AppColors.textMuted,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    overview.trendLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: hasScore
                                          ? AppColors.deepForest
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 9),
                          Text(
                            'Cleanliness Overview',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            overview.statusLabel,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: hasScore
                                  ? AppColors.primaryGreen
                                  : AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            overview.summary,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontSize: 13, height: 1.38),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: isCompact ? 10 : 14),
                    EcoAnimatedProgressRing(
                      score: overview.score,
                      size: isCompact ? 80 : 94,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.subtleDivider),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var i = 0; i < overview.metrics.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: _MetricTile(metric: overview.metrics[i]),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.metric});

  final CleanlinessMetric metric;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white,
            AppColors.mintGlow,
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepForest.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: AppColors.mintSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  metric.icon,
                  size: 14,
                  color: AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    metric.value,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            metric.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
