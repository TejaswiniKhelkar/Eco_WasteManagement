import 'package:flutter/material.dart';

import '../models/home_models.dart';
import '../theme/app_theme.dart';
import '../widgets/cleanliness_overview_card.dart';
import '../widgets/home_header.dart';
import '../widgets/nearby_hotspots_section.dart';
import '../widgets/report_waste_button.dart';
import '../widgets/waste_tips_section.dart';
import 'report_waste_screen.dart';

/// Main EcoCycle home screen featuring cleanliness metrics, quick waste
/// reporting, nearby hotspots, and daily waste management tips.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateToTab,
  });

  final ValueChanged<int> onNavigateToTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final Set<String> _bookmarkedTipIds = {'t1'};

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openReportWaste() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const ReportWasteScreen(),
      ),
    );
  }

  void _toggleTipBookmark(String tipId) {
    setState(() {
      if (_bookmarkedTipIds.contains(tipId)) {
        _bookmarkedTipIds.remove(tipId);
      } else {
        _bookmarkedTipIds.add(tipId);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const overview = EcoCycleSampleData.cleanlinessOverview;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFECF8F1),
            AppColors.scaffoldBackground,
            AppColors.scaffoldBackground,
          ],
          stops: [0.0, 0.28, 1.0],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth >= 600 ? 28.0 : 20.0;
            final isWideLayout = constraints.maxWidth >= 860;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    12,
                    horizontalPadding,
                    28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HomeHeader(
                        userName: 'Maya',
                        districtName: overview.zoneName,
                        onNotificationTap: () => _showMessage(
                          'All neighborhood pickup alerts are up to date.',
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (isWideLayout)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Expanded(
                              flex: 7,
                              child: CleanlinessOverviewCard(overview: overview),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ReportWasteButton(
                                    onPressed: _openReportWaste,
                                  ),
                                  const SizedBox(height: 14),
                                  const _CommunityImpactBanner(),
                                ],
                              ),
                            ),
                          ],
                        )
                      else ...[
                        const CleanlinessOverviewCard(overview: overview),
                        const SizedBox(height: 14),
                        ReportWasteButton(
                          onPressed: _openReportWaste,
                        ),
                      ],
                      const SizedBox(height: 26),
                      NearbyHotspotsSection(
                        hotspots: EcoCycleSampleData.nearbyHotspots,
                        onViewMapTap: () => widget.onNavigateToTab(1),
                        onHotspotTap: (hotspot) => _showMessage(
                          '${hotspot.title} • ${hotspot.wasteType}',
                        ),
                      ),
                      const SizedBox(height: 26),
                      WasteTipsSection(
                        tips: EcoCycleSampleData.wasteTips,
                        bookmarkedTipIds: _bookmarkedTipIds,
                        onToggleBookmark: _toggleTipBookmark,
                        onTipTap: (tip) => _showMessage(tip.title),
                      ),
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

class _CommunityImpactBanner extends StatelessWidget {
  const _CommunityImpactBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: AppColors.cardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.mintSurface,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.volunteer_activism_rounded,
              color: AppColors.primaryGreen,
            ),
          ),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Next Collection Window',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Dry recyclables pickup tomorrow at 7:30 AM',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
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
