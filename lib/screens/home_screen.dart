import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/auth_models.dart';
import '../models/home_models.dart';
import '../models/report_waste_models.dart';
import '../services/authority_discovery_service.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../widgets/cleanliness_overview_card.dart';
import '../widgets/design_system/design_system.dart';
import '../widgets/home_header.dart';
import '../widgets/home_quick_actions.dart';
import '../widgets/nearby_hotspots_section.dart';
import '../widgets/recent_reports_section.dart';
import '../widgets/report_waste/nearby_authorities_card.dart';
import '../widgets/report_waste_button.dart';
import '../widgets/section_header.dart';
import '../widgets/waste_tips_section.dart';
import 'notifications/notification_center_screen.dart';
import 'report_waste_screen.dart';
import 'segregation_guide_screen.dart';

/// Main EcoCycle home dashboard with minimal copy, icon-led quick actions,
/// camera waste reporting, live heatmap entry, nearby services, and
/// cleanliness progress.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateToTab,
    this.reportService,
    this.locationService = const GeolocatorLocationService(),
    this.authorityDiscoveryService,
    this.userName = 'Maya',
    this.notificationService,
    this.session,
    this.mapTileProvider,
  });

  final ValueChanged<int> onNavigateToTab;
  final WasteReportService? reportService;
  final LocationService locationService;
  final AuthorityDiscoveryService? authorityDiscoveryService;
  final String userName;
  final NotificationService? notificationService;
  final AuthUserSession? session;
  final TileProvider? mapTileProvider;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final Set<String> _bookmarkedTipIds = {'t1'};

  AuthorityDiscoveryService get _authorityService =>
      widget.authorityDiscoveryService ??
      (SupabaseConfig.isConfigured
          ? SupabaseAuthorityDiscoveryService(client: Supabase.instance.client)
          : const UnconfiguredAuthorityDiscoveryService());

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

  void _openNearbyServices() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _NearbyCollectionServicesSheet(
        locationService: widget.locationService,
        authorityService: _authorityService,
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
                          const SizedBox(height: 14),
                          if (isWideLayout)
                            EcoEntranceTransition(
                              order: 1,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Expanded(
                                    flex: 7,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SectionHeader(
                                          title: 'Cleanliness Progress',
                                          subtitle:
                                              'Verified community resolution tracking',
                                        ),
                                        SizedBox(height: 10),
                                        CleanlinessOverviewCard(
                                          overview: overview,
                                        ),
                                      ],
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
                            EcoEntranceTransition(
                              order: 1,
                              child: ReportWasteButton(
                                onPressed: _openReportWaste,
                              ),
                            ),
                            const SizedBox(height: 14),
                            EcoEntranceTransition(
                              order: 2,
                              child: HomeQuickActions(
                                onOpenHeatmap: () => widget.onNavigateToTab(1),
                                onOpenMyReports: () =>
                                    widget.onNavigateToTab(2),
                                onOpenNearbyServices: _openNearbyServices,
                                onOpenSegregationGuide: _openSegregationGuide,
                              ),
                            ),
                            const SizedBox(height: 20),
                            const EcoEntranceTransition(
                              order: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SectionHeader(
                                    title: 'Cleanliness Progress',
                                    subtitle:
                                        'Verified neighborhood resolution status',
                                  ),
                                  SizedBox(height: 10),
                                  CleanlinessOverviewCard(
                                    overview: overview,
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (isWideLayout) ...[
                            const SizedBox(height: AppSpacing.lg),
                            EcoEntranceTransition(
                              order: 2,
                              child: HomeQuickActions(
                                onOpenHeatmap: () => widget.onNavigateToTab(1),
                                onOpenMyReports: () =>
                                    widget.onNavigateToTab(2),
                                onOpenNearbyServices: _openNearbyServices,
                                onOpenSegregationGuide: _openSegregationGuide,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.xl),
                          EcoEntranceTransition(
                            order: 3,
                            child: RecentReportsSection(
                              reportService: widget.reportService,
                              locationService: widget.locationService,
                              onViewAllTap: () => widget.onNavigateToTab(2),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          EcoEntranceTransition(
                            order: 4,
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

class _NearbyCollectionServicesSheet extends StatefulWidget {
  const _NearbyCollectionServicesSheet({
    required this.locationService,
    required this.authorityService,
  });

  final LocationService locationService;
  final AuthorityDiscoveryService authorityService;

  @override
  State<_NearbyCollectionServicesSheet> createState() =>
      _NearbyCollectionServicesSheetState();
}

class _NearbyCollectionServicesSheetState
    extends State<_NearbyCollectionServicesSheet> {
  bool _isLoading = true;
  GpsCoordinates? _coordinates;
  String? _locationError;
  AuthorityDiscoveryResult? _result;

  @override
  void initState() {
    super.initState();
    _loadNearbyServices();
  }

  Future<void> _loadNearbyServices() async {
    setState(() {
      _isLoading = true;
      _locationError = null;
    });

    final gps = await widget.locationService.fetchCurrentLocation();
    if (!mounted) return;

    if (!gps.isSuccess || gps.coordinates == null || !gps.coordinates!.isValid) {
      setState(() {
        _isLoading = false;
        _coordinates = null;
        _locationError =
            gps.message ?? 'Enable location access to find nearby services.';
      });
      return;
    }

    final coords = gps.coordinates!;
    final result = await widget.authorityService.discoverNearbyAuthorities(
      latitude: coords.latitude,
      longitude: coords.longitude,
    );
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      _coordinates = coords;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.subtleDivider,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text('Nearby Collection Services', style: textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Registered municipal authorities and waste collection teams within 20 km of your GPS location.',
                style: textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              if (_locationError != null && !_isLoading)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.warningAmberBg,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.location_off_rounded,
                        size: 18,
                        color: AppColors.warningAmber,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _locationError!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.warningAmber,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _loadNearbyServices,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              else
                NearbyAuthoritiesCard(
                  hasValidCoordinates: _coordinates?.isValid ?? false,
                  isLocationConfirmed: _coordinates?.isValid ?? false,
                  isLoading: _isLoading,
                  result: _result,
                  onRetry: _loadNearbyServices,
                ),
            ],
          ),
        ),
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
