import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/cleanliness_dashboard_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Displays daily, weekly, and monthly incident reporting vs verified cleanup
/// trends with lightweight native Flutter rendering.
class IncidentTrendChartCard extends StatelessWidget {
  const IncidentTrendChartCard({
    super.key,
    required this.granularity,
    required this.points,
    required this.isLoading,
    required this.onGranularityChanged,
    this.errorMessage,
    this.onRetry,
  });

  final TrendGranularity granularity;
  final List<CleanlinessTrendPoint> points;
  final bool isLoading;
  final ValueChanged<TrendGranularity> onGranularityChanged;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final totalReported =
        points.fold<int>(0, (sum, p) => sum + p.reportedIncidents);
    final totalVerified =
        points.fold<int>(0, (sum, p) => sum + p.verifiedResolvedIncidents);

    return EcoLayeredCard(
      key: const ValueKey('incident_trend_chart_card'),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 460;
              final titleBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Incident & Cleanup Trends',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Reported canonical incidents compared with authority-verified cleanups',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              );

              final switcher = _GranularitySelector(
                selected: granularity,
                onChanged: onGranularityChanged,
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    titleBlock,
                    const SizedBox(height: AppSpacing.sm),
                    switcher,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: titleBlock),
                  const SizedBox(width: AppSpacing.sm),
                  switcher,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              _LegendItem(
                color: AppColors.warningAmber,
                label: 'Reported ($totalReported)',
              ),
              _LegendItem(
                color: AppColors.primaryGreen,
                label: 'Verified Cleaned ($totalVerified)',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (isLoading)
            const SizedBox(
              height: 190,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (errorMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.mintGlow,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.subtleDivider),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.analytics_outlined,
                    size: 26,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    errorMessage!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (onRetry != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    TextButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Retry Trends'),
                    ),
                  ],
                ],
              ),
            )
          else if (points.isEmpty)
            Container(
              key: const ValueKey('trend_empty_state'),
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.mintGlow,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.subtleDivider),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.bar_chart_rounded,
                    size: 28,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(height: AppSpacing.xs),
                  Text(
                    'No trend records match the selected ward, status, or date window.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            _TrendChartBody(
              points: points,
              granularity: granularity,
            ),
        ],
      ),
    );
  }
}

class _GranularitySelector extends StatelessWidget {
  const _GranularitySelector({
    required this.selected,
    required this.onChanged,
  });

  final TrendGranularity selected;
  final ValueChanged<TrendGranularity> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.mintSurface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.softMintBorder),
      ),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final g in TrendGranularity.values)
            InkWell(
              key: ValueKey('trend_granularity_${g.apiKey}'),
              borderRadius: BorderRadius.circular(AppRadii.sm),
              onTap: () => onChanged(g),
              child: AnimatedContainer(
                duration: AppMotion.fast,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: selected == g
                      ? AppColors.primaryGreen
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Text(
                  g.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: selected == g
                        ? Colors.white
                        : AppColors.deepForest,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _TrendChartBody extends StatelessWidget {
  const _TrendChartBody({
    required this.points,
    required this.granularity,
  });

  final List<CleanlinessTrendPoint> points;
  final TrendGranularity granularity;

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatBucketLabel(DateTime dt) {
    return switch (granularity) {
      TrendGranularity.daily => '${dt.day}/${dt.month}',
      TrendGranularity.weekly => '${dt.day} ${_months[dt.month - 1]}',
      TrendGranularity.monthly => '${_months[dt.month - 1]} ${dt.year % 100}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final visible = points.length > 14
        ? points.sublist(points.length - 14)
        : points;
    var maxCount = 1;
    for (final p in visible) {
      maxCount = math.max(
        maxCount,
        math.max(p.reportedIncidents, p.verifiedResolvedIncidents),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 184,
          child: CustomPaint(
            painter: _TrendGroupedBarPainter(
              points: visible,
              maxCount: maxCount,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const SizedBox(width: 28),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (var i = 0; i < visible.length; i++)
                    Expanded(
                      child: Text(
                        _shouldShowLabel(i, visible.length)
                            ? _formatBucketLabel(visible[i].bucketStart)
                            : '',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  bool _shouldShowLabel(int index, int count) {
    if (count <= 7) return true;
    final step = (count / 6).ceil();
    return index % step == 0 || index == count - 1;
  }
}

class _TrendGroupedBarPainter extends CustomPainter {
  const _TrendGroupedBarPainter({
    required this.points,
    required this.maxCount,
  });

  final List<CleanlinessTrendPoint> points;
  final int maxCount;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width <= 0 || size.height <= 0) return;

    const leftAxisWidth = 28.0;
    const topPad = 8.0;
    const bottomPad = 6.0;
    final chartWidth = size.width - leftAxisWidth;
    final chartHeight = size.height - topPad - bottomPad;
    if (chartWidth <= 0 || chartHeight <= 0) return;

    final gridPaint = Paint()
      ..color = AppColors.subtleDivider
      ..strokeWidth = 1;

    // Draw 3 horizontal guide lines with integer axis labels.
    const steps = 3;
    for (var i = 0; i <= steps; i++) {
      final ratio = i / steps;
      final y = topPad + chartHeight * (1.0 - ratio);
      canvas.drawLine(
        Offset(leftAxisWidth, y),
        Offset(size.width, y),
        gridPaint,
      );

      final tickVal = (maxCount * ratio).round();
      final tp = TextPainter(
        text: TextSpan(
          text: '$tickVal',
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftAxisWidth - 4);
      tp.paint(
        canvas,
        Offset(leftAxisWidth - tp.width - 6, y - tp.height / 2),
      );
    }

    final reportedPaint = Paint()..color = AppColors.warningAmber;
    final verifiedPaint = Paint()..color = AppColors.primaryGreen;

    final slotWidth = chartWidth / points.length;
    final barWidth = math.min(12.0, math.max(4.0, slotWidth * 0.28));
    final pairGap = math.max(2.0, barWidth * 0.24);
    final baselineY = topPad + chartHeight;

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final centerX = leftAxisWidth + slotWidth * (i + 0.5);

      final reportedH =
          (p.reportedIncidents / maxCount).clamp(0.0, 1.0) * chartHeight;
      final verifiedH =
          (p.verifiedResolvedIncidents / maxCount).clamp(0.0, 1.0) *
              chartHeight;

      if (reportedH > 0) {
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(
            centerX - barWidth - (pairGap / 2),
            baselineY - reportedH,
            barWidth,
            reportedH,
          ),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        );
        canvas.drawRRect(rect, reportedPaint);
      }

      if (verifiedH > 0) {
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(
            centerX + (pairGap / 2),
            baselineY - verifiedH,
            barWidth,
            verifiedH,
          ),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        );
        canvas.drawRRect(rect, verifiedPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TrendGroupedBarPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.maxCount != maxCount;
  }
}
