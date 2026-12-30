import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'design_system/design_system.dart';
import 'ecocycle_logo.dart';
import 'floating_eco_illustration.dart';

/// Top brand bar and 3D-inspired layered welcome hero banner for Home.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.userName,
    required this.districtName,
    required this.onNotificationTap,
    this.unreadNotificationCount = 0,
  });

  final String userName;
  final String districtName;
  final VoidCallback onNotificationTap;
  final int unreadNotificationCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const EcoCycleLogo(),
            const Spacer(),
            EcoPressScale(
              listenOnly: true,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.glassWhite,
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  border: Border.all(color: AppColors.softMintBorder),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.deepForest.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    onTap: onNotificationTap,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(
                            Icons.notifications_none_rounded,
                            size: 22,
                            color: AppColors.deepForest,
                          ),
                          if (unreadNotificationCount > 0)
                            Positioned(
                              top: -5,
                              right: -5,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.alertCoral,
                                  borderRadius:
                                      BorderRadius.circular(AppRadii.pill),
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.4,
                                  ),
                                ),
                                child: Text(
                                  unreadNotificationCount > 99
                                      ? '99+'
                                      : '$unreadNotificationCount',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            )
                          else
                            Positioned(
                              top: 1,
                              right: 1,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: AppColors.vibrantEmerald,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        EcoLayeredCard(
          gradient: AppGradients.mintHeroSurface,
          borderRadius: AppRadii.xl,
          shadows: AppShadows.elevatedHero,
          padding: EdgeInsets.zero,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 340;
              final illustrationSize = isCompact ? 62.0 : 74.0;

              return Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 14 : 18,
                  vertical: isCompact ? 14 : 15,
                ),
                child: Row(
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
                            tintColor: Colors.white.withValues(alpha: 0.78),
                            borderColor: AppColors.softMintBorder,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 13,
                                  color: AppColors.primaryGreen,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    districtName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.deepForest,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Welcome back, $userName',
                            style: textTheme.headlineMedium?.copyWith(
                              fontSize: isCompact ? 22 : 23.5,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Track neighborhood cleanliness and help keep your community green.',
                            style: textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              height: 1.38,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: isCompact ? 10 : 14),
                    FloatingEcoIllustration(size: illustrationSize),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
