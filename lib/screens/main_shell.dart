import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/waste_report.dart';
import '../services/auth_controller.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/supabase_waste_report_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../widgets/design_system/design_system.dart';
import 'home_screen.dart';
import 'map_screen.dart';
import 'profile_screen.dart';
import 'reports_screen.dart';

/// Top-level navigation shell hosting lazy-mounted tabs and a smooth
/// glass-inspired bottom navigation dock.
class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    this.locationService = const GeolocatorLocationService(),
    this.reportService,
    this.mapTileProvider,
    this.authController,
    this.notificationService,
  });

  final LocationService locationService;
  final WasteReportService? reportService;
  final TileProvider? mapTileProvider;
  final AuthController? authController;
  final NotificationService? notificationService;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final WasteReportService _reportService;
  final Set<int> _mountedTabs = <int>{0};
  int _selectedIndex = 0;
  WasteReport? _focusedMapReport;

  @override
  void initState() {
    super.initState();
    _reportService = widget.reportService ??
        (SupabaseConfig.isConfigured
            ? SupabaseWasteReportService(client: Supabase.instance.client)
            : SampleWasteReportService());
  }

  void _onDestinationSelected(int index) {
    setState(() {
      _mountedTabs.add(index);
      _selectedIndex = index;
    });
  }

  void _openReportOnMap(WasteReport report) {
    setState(() {
      _focusedMapReport = report;
      _mountedTabs.add(1);
      _selectedIndex = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeController = widget.authController;
    final citizenName =
        activeController?.session?.profile.displayName ?? 'Maya';

    final screens = <Widget>[
      TickerMode(
        enabled: _selectedIndex == 0,
        child: HomeScreen(
          onNavigateToTab: _onDestinationSelected,
          reportService: _reportService,
          locationService: widget.locationService,
          userName: citizenName,
          notificationService: widget.notificationService,
          session: activeController?.session,
          mapTileProvider: widget.mapTileProvider,
        ),
      ),
      if (_mountedTabs.contains(1))
        TickerMode(
          enabled: _selectedIndex == 1,
          child: MapScreen(
            isActive: _selectedIndex == 1,
            citizenHeatmapMode: true,
            locationService: widget.locationService,
            reportService: _reportService,
            tileProvider: widget.mapTileProvider,
            focusedReport: _focusedMapReport,
          ),
        )
      else
        const SizedBox.shrink(),
      if (_mountedTabs.contains(2))
        TickerMode(
          enabled: _selectedIndex == 2,
          child: ReportsScreen(
            reportService: _reportService,
            notificationService: widget.notificationService,
            onViewReportOnMap: _openReportOnMap,
          ),
        )
      else
        const SizedBox.shrink(),
      if (_mountedTabs.contains(3))
        TickerMode(
          enabled: _selectedIndex == 3,
          child: activeController != null
              ? ProfileScreen(controller: activeController)
              : const _PlaceholderTabScreen(
                  icon: Icons.person_rounded,
                  title: 'Profile',
                  subtitle:
                      'Manage your eco points, badges, and district preferences.',
                ),
        )
      else
        const SizedBox.shrink(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: _EcoBottomNavBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onDestinationSelected,
      ),
    );
  }
}

class _EcoBottomNavBar extends StatelessWidget {
  const _EcoBottomNavBar({
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  static const _items = <_NavItem>[
    _NavItem(
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    _NavItem(
      label: 'Map',
      icon: Icons.map_outlined,
      selectedIcon: Icons.map_rounded,
    ),
    _NavItem(
      label: 'Reports',
      icon: Icons.assignment_outlined,
      selectedIcon: Icons.assignment_rounded,
    ),
    _NavItem(
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.glassWhite,
        border: const Border(
          top: BorderSide(color: AppColors.softMintBorder),
        ),
        boxShadow: AppShadows.glassDock,
      ),
      padding: EdgeInsets.fromLTRB(12, 8, 12, bottomInset > 0 ? bottomInset : 10),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Row(
            children: List.generate(_items.length, (index) {
              final item = _items[index];
              final isSelected = index == selectedIndex;

              return Expanded(
                child: _NavDestinationTile(
                  item: item,
                  isSelected: isSelected,
                  onTap: () => onDestinationSelected(index),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _NavDestinationTile extends StatelessWidget {
  const _NavDestinationTile({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  final _NavItem item;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : AppMotion.fast;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        splashColor: AppColors.vibrantEmerald.withValues(alpha: 0.08),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: duration,
                curve: AppMotion.standardCurve,
                padding: EdgeInsets.symmetric(
                  horizontal: isSelected ? 18 : 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppColors.mintSurface,
                            AppColors.softMint,
                          ],
                        )
                      : null,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: isSelected
                      ? Border.all(color: AppColors.softMintBorder)
                      : null,
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color:
                                AppColors.primaryGreen.withValues(alpha: 0.14),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: AnimatedScale(
                  scale: isSelected ? 1.08 : 1.0,
                  duration: duration,
                  curve: AppMotion.standardCurve,
                  child: Icon(
                    isSelected ? item.selectedIcon : item.icon,
                    size: 22,
                    color: isSelected
                        ? AppColors.primaryGreen
                        : AppColors.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              AnimatedDefaultTextStyle(
                duration: duration,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color:
                      isSelected ? AppColors.deepForest : AppColors.textMuted,
                ),
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _PlaceholderTabScreen extends StatelessWidget {
  const _PlaceholderTabScreen({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: EcoLayeredCard(
              borderRadius: AppRadii.xl,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: AppColors.mintSurface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.softMintBorder),
                    ),
                    child: Icon(
                      icon,
                      size: 30,
                      color: AppColors.primaryGreen,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(title, style: textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
