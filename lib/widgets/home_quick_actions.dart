import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'design_system/design_system.dart';

/// Clean, icon-led quick-action grid for core EcoCycle citizen workflows.
class HomeQuickActions extends StatelessWidget {
  const HomeQuickActions({
    super.key,
    required this.onOpenHeatmap,
    required this.onOpenMyReports,
    required this.onOpenNearbyServices,
    required this.onOpenSegregationGuide,
  });

  final VoidCallback onOpenHeatmap;
  final VoidCallback onOpenMyReports;
  final VoidCallback onOpenNearbyServices;
  final VoidCallback onOpenSegregationGuide;

  @override
  Widget build(BuildContext context) {
    final items = <_QuickActionData>[
      _QuickActionData(
        keyName: 'quick_action_heatmap',
        title: 'Live Garbage Heatmap',
        subtitle: 'Density map',
        icon: Icons.thermostat_rounded,
        accentColor: AppColors.primaryGreen,
        onTap: onOpenHeatmap,
      ),
      _QuickActionData(
        keyName: 'quick_action_my_reports',
        title: 'My Reports',
        subtitle: 'Track status',
        icon: Icons.assignment_turned_in_outlined,
        accentColor: AppColors.vibrantEmerald,
        onTap: onOpenMyReports,
      ),
      _QuickActionData(
        keyName: 'quick_action_nearby_services',
        title: 'Nearby Collection Services',
        subtitle: 'Within 20 km',
        icon: Icons.local_shipping_outlined,
        accentColor: AppColors.deepForest,
        onTap: onOpenNearbyServices,
      ),
      _QuickActionData(
        keyName: 'quick_action_segregation',
        title: 'Waste Sorting Guide',
        subtitle: 'Recycling rules',
        icon: Icons.recycling_rounded,
        accentColor: AppColors.primaryGreen,
        onTap: onOpenSegregationGuide,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final useFourColumns = constraints.maxWidth >= 680;
        if (useFourColumns) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: _QuickActionCard(item: items[i])),
                ],
              ],
            ),
          );
        }

        return Column(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _QuickActionCard(item: items[0])),
                  const SizedBox(width: 12),
                  Expanded(child: _QuickActionCard(item: items[1])),
                ],
              ),
            ),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: _QuickActionCard(item: items[2])),
                  const SizedBox(width: 12),
                  Expanded(child: _QuickActionCard(item: items[3])),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _QuickActionData {
  const _QuickActionData({
    required this.keyName,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onTap,
  });

  final String keyName;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({required this.item});

  final _QuickActionData item;

  @override
  Widget build(BuildContext context) {
    return EcoPressScale(
      onTap: item.onTap,
      child: EcoLayeredCard(
        key: ValueKey<String>(item.keyName),
        borderRadius: AppRadii.lg,
        padding: const EdgeInsets.all(14),
        shadows: AppShadows.layeredCard,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.mintSurface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.softMintBorder),
              ),
              child: Icon(
                item.icon,
                color: item.accentColor,
                size: 21,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                height: 1.25,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              item.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
