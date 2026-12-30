import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/auth_models.dart';
import '../models/home_models.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cleanliness_overview_card.dart';
import '../widgets/design_system/design_system.dart';
import '../widgets/home_header.dart';
import '../widgets/nearby_hotspots_section.dart';
import '../widgets/recent_reports_section.dart';
import '../widgets/report_waste_button.dart';
import '../widgets/waste_tips_section.dart';
import 'notifications/notification_center_screen.dart';
import 'report_waste_screen.dart';
import 'segregation_guide_screen.dart';

/// Main EcoCycle home dashboard with 3D-inspired layered cards, animated
/// eco emblem, cleanliness gauge, quick reporting CTA, nearby hotspots,
/// recent reports, and daily waste management tips.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateToTab,
    this.reportService,
    this.locationService = const GeolocatorLocationService(),
    this.userName = 'Maya',
    this.notificationService,
    this.session,
    this.mapTileProvider,
  });

  final ValueChanged<int> onNavigateToTab;
  final WasteReportService? reportService;
  final LocationService locationService;
  final String userName;
  final NotificationService? notificationService;
  final AuthUserSession? session;
  final TileProvider? mapTileProvider;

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
        builder: (_) => ReportWasteScreen(
          reportService: widget.reportService,
          locationService: widget.locationService,
          onViewReports: () => widget.onNavigateToTab(2),
        ),
      ),
    );
  }

  void _openSegregationGuide() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SegregationGuideScreen(),
      ),
    );
  }

  void _openNotifications() {
    final notif = widget.notificationService;
    if (notif == null) {
      _showMessage('Sign in to view live incident & report notifications.');
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationCenterScreen(
          session: widget.session,
          notificationService: notif,
          reportService: widget.reportService,
          locationService: widget.locationService,
          mapTileProvider: widget.mapTileProvider,
        ),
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
        gradient: AppGradients.screenBackdrop,
      ),
      child: Stack(
        children: [
          // Subtle ambient soft-mint aura behind the hero zone.
          Positioned(
            top: -70,
            right: -50,
            child: IgnorePointer(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.emeraldGlow.withValues(alpha: 0.16),
                      AppColors.emeraldGlow.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final horizontalPadding =
                    constraints.maxWidth >= 600 ? 28.0 : 20.0;
                final isWideLayout = constraints.maxWidth >= 860;

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        10,
                        horizontalPadding,
                        32,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          EcoEntranceTransition(
                            order: 0,
                            child: widget.notificationService != null
                                ? ValueListenableBuilder<int>(
                                    valueListenable:
                                        widget.notificationService!.unreadCount,
                                    builder: (context, count, _) => HomeHeader(
                                      userName: widget.userName,
                                      districtName: overview.zoneName,
                                      unreadNotificationCount: count,
                                      onNotificationTap: _openNotifications,
                                    ),
                                  )
                                : HomeHeader(
                                    userName: widget.userName,
                                    districtName: overview.zoneName,
                                    onNotificationTap: _openNotifications,
                                  ),
                          ),
                          const SizedBox(height: 12),
                          if (isWideLayout)
                            EcoEntranceTransition(
                              order: 1,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Expanded(
                                    flex: 7,
                                    child: CleanlinessOverviewCard(
                                      overview: overview,
                                    ),
                                  ),
                                  const SizedBox(width: 18),
                                  Expanded(
                                    flex: 5,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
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
                              ),
                            )
                          else ...[
                            const EcoEntranceTransition(
                              order: 1,
                              child: CleanlinessOverviewCard(
                                overview: overview,
                              ),
                            ),
                            const SizedBox(height: 14),
                            EcoEntranceTransition(
                              order: 2,
                              child: ReportWasteButton(
                                onPressed: _openReportWaste,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xl),
                          EcoEntranceTransition(
                            order: 3,
                            child: NearbyHotspotsSection(
                              hotspots: EcoCycleSampleData.nearbyHotspots,
                              onViewMapTap: () => widget.onNavigateToTab(1),
                              onHotspotTap: (hotspot) => _showMessage(
                                '${hotspot.title} • ${hotspot.wasteType}',
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          EcoEntranceTransition(
                            order: 4,
                            child: RecentReportsSection(
                              reportService: widget.reportService,
                              locationService: widget.locationService,
                              onViewAllTap: () => widget.onNavigateToTab(2),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          EcoEntranceTransition(
                            order: 5,
                            child: WasteTipsSection(
                              tips: EcoCycleSampleData.wasteTips,
                              bookmarkedTipIds: _bookmarkedTipIds,
                              onToggleBookmark: _toggleTipBookmark,
                              onTipTap: (tip) => _showMessage(tip.title),
                              onViewGuideTap: _openSegregationGuide,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CommunityImpactBanner extends StatelessWidget {
  const _CommunityImpactBanner();

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      borderRadius: AppRadii.lg,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.mintSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.softMintBorder),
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
