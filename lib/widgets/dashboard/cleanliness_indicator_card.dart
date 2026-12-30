import 'package:flutter/material.dart';

import '../../models/cleanliness_dashboard_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Displays the defensible Cleanliness Index separately from Verified Resolution
/// Rate, surfaces sample size & confidence badges, and explains the methodology.
class CleanlinessIndicatorCard extends StatefulWidget {
  const CleanlinessIndicatorCard({
    super.key,
    required this.summary,
    this.selectedWardLabel,
  });

  final OverallCleanlinessSummary summary;
  final String? selectedWardLabel;

  @override
  State<CleanlinessIndicatorCard> createState() =>
      _CleanlinessIndicatorCardState();
}

class _CleanlinessIndicatorCardState extends State<CleanlinessIndicatorCard> {
  bool _showMethodology = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final score = s.cleanlinessScore;
    final hasScore = score != null;
    final rate = s.verifiedResolutionRatePercent;
    final coverage = s.assignedWardCoveragePercent;

    final statusLabel = !hasScore
        ? 'Insufficient Data'
        : score >= 80
            ? 'Strong Condition'
            : score >= 60
                ? 'Moderate Condition'
                : 'Needs Attention';

    final (Color badgeBg, Color badgeFg) = switch (s.confidence) {
      CleanlinessConfidence.high => (
          AppColors.softMint,
          AppColors.deepForest,
        ),
      CleanlinessConfidence.moderate => (
          AppColors.infoTealBg,
          AppColors.infoTeal,
        ),
      CleanlinessConfidence.low => (
          AppColors.warningAmberBg,
          AppColors.warningAmber,
        ),
      CleanlinessConfidence.insufficient => (
          const Color(0xFFF1F5F9),
          AppColors.textSecondary,
        ),
    };

    return EcoLayeredCard(
      key: const ValueKey('cleanliness_indicator_card'),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      gradient: AppGradients.mintHeroSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.selectedWardLabel == null
                          ? 'Operational Cleanliness Index'
                          : '${widget.selectedWardLabel} Operational Cleanliness Index',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Reflects incident resolution and verification performance, not a direct physical survey of ground cleanliness.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  s.confidence.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 430;
              final gauge = EcoAnimatedProgressRing(
                score: hasScore ? score.round() : null,
                size: narrow ? 96 : 108,
              );

              final details = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: hasScore
                          ? AppColors.deepForest
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    hasScore
                        ? 'Operational Index ${score.toStringAsFixed(1)} / 100 across ${s.totalIncidents} total canonical incidents (${s.totalCitizenReports} total citizen reports).'
                        : 'At least ${CleanlinessIndicatorCalculator.minIncidentsForCleanlinessScore} canonical incidents with timestamps and consistent status data are required before computing a score.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      _MetricPill(
                        label: 'Total Canonical Incidents',
                        value: '${s.totalIncidents}',
                      ),
                      _MetricPill(
                        label: 'Total Citizen Reports',
                        value: '${s.totalCitizenReports}',
                      ),
                      _MetricPill(
                        label: 'Verified Resolution Rate',
                        value: rate == null
                            ? 'Insufficient Data'
                            : '${rate.toStringAsFixed(1)}%',
                      ),
                      _MetricPill(
                        label: 'Data Coverage',
                        value: coverage == null
                            ? 'No Data'
                            : '${coverage.toStringAsFixed(0)}%',
                      ),
                      _MetricPill(
                        label: 'Sufficient Wards',
                        value: '${s.wardsWithSufficientData}/${s.totalWards}',
                      ),
                    ],
                  ),
                ],
              );

              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(child: gauge),
                    const SizedBox(height: AppSpacing.md),
                    details,
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  gauge,
                  const SizedBox(width: AppSpacing.lg),
                  Expanded(child: details),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1, color: AppColors.subtleDivider),
          const SizedBox(height: AppSpacing.xs),
          InkWell(
            key: const ValueKey('toggle_methodology_button'),
            borderRadius: BorderRadius.circular(AppRadii.sm),
            onTap: () => setState(() => _showMethodology = !_showMethodology),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.science_outlined,
                    size: 17,
                    color: AppColors.primaryGreen,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Operational Cleanliness Index methodology & limitations',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.deepForest,
                      ),
                    ),
                  ),
                  Icon(
                    _showMethodology
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppColors.deepForest,
                  ),
                ],
              ),
            ),
          ),
          if (_showMethodology)
            Container(
              key: const ValueKey('methodology_details_panel'),
              margin: const EdgeInsets.only(top: AppSpacing.xs),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.subtleDivider),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Formula: 50% Verified Resolution + 35% Active Backlog Clearance + 15% Verification Integrity',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.deepForest,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '• Operational Scope: This index measures incident resolution and verification performance, not a direct physical measurement of environmental cleanliness.\n'
                    '• Verification Integrity: Computed as verified resolved / resolved incidents (0 when zero incidents are resolved or verified — unverified cleanups earn zero verification points).\n'
                    '• Total Canonical Incidents vs Total Citizen Reports: Multiple citizen submissions attached to one physical waste incident count as one canonical incident.\n'
                    '• Data Guardrails: Wards with fewer than 5 canonical incidents, missing update timestamps, or inconsistent counts display "Insufficient Data".',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: AppColors.subtleDivider),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
