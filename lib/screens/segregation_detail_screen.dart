import 'package:flutter/material.dart';

import '../models/segregation_guide.dart';
import '../theme/app_theme.dart';
import '../widgets/segregation/segregation_detail_sections.dart';

/// Detail view presenting examples, disposal steps, recycling, optional
/// composting guidance, and safety precautions for a waste category.
class SegregationDetailScreen extends StatelessWidget {
  const SegregationDetailScreen({
    super.key,
    required this.item,
  });

  final SegregationGuideItem item;

  @override
  Widget build(BuildContext context) {
    final category = item.category;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: AppColors.scaffoldBackground,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textPrimary,
                size: 20,
              ),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              category.label,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.textPrimary,
              ),
            ),
            const Text(
              'Waste Segregation Guide',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.subtleDivider),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth >= 600 ? 28.0 : 20.0;
            final isWideLayout = constraints.maxWidth >= 840;

            final heroCard = SegregationHeroCard(item: item);
            final examplesCard = SegregationExamplesCard(
              examples: item.examples,
            );
            final stepsCard = SegregationDisposalStepsCard(
              steps: item.disposalSteps,
            );
            final recyclingCard = SegregationGuidanceInfoCard(
              icon: Icons.recycling_rounded,
              title: 'Recycling Possibilities',
              body: item.recyclingPossibilities,
              badgeLabel: item.isRecyclable ? 'Recyclable' : 'Non-recyclable',
              accentColor: item.isRecyclable
                  ? AppColors.primaryGreen
                  : AppColors.textSecondary,
              tintColor: item.isRecyclable
                  ? AppColors.mintSurface
                  : AppColors.scaffoldBackground,
            );
            final compostingCard = item.isCompostable
                ? SegregationGuidanceInfoCard(
                    icon: Icons.compost_rounded,
                    title: 'Composting Guidance',
                    body: item.compostingGuidance!,
                    badgeLabel: 'Compostable',
                    accentColor: AppColors.deepForest,
                    tintColor: AppColors.mintSurface,
                  )
                : null;
            final safetyCard = SegregationSafetyCard(
              precautions: item.safetyPrecautions,
            );

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    20,
                    horizontalPadding,
                    32,
                  ),
                  child: isWideLayout
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  heroCard,
                                  const SizedBox(height: 16),
                                  examplesCard,
                                  const SizedBox(height: 16),
                                  stepsCard,
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  recyclingCard,
                                  if (compostingCard != null) ...[
                                    const SizedBox(height: 16),
                                    compostingCard,
                                  ],
                                  const SizedBox(height: 16),
                                  safetyCard,
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            heroCard,
                            const SizedBox(height: 16),
                            examplesCard,
                            const SizedBox(height: 16),
                            stepsCard,
                            const SizedBox(height: 16),
                            recyclingCard,
                            if (compostingCard != null) ...[
                              const SizedBox(height: 16),
                              compostingCard,
                            ],
                            const SizedBox(height: 16),
                            safetyCard,
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
