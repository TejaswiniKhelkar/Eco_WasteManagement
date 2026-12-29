import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Explicit unavailable banner displayed when Satellite View is selected without
/// a licensed `SATELLITE_TILE_URL` environment configuration.
class SatelliteUnavailableBanner extends StatelessWidget {
  const SatelliteUnavailableBanner({
    super.key,
    required this.onSwitchToStandard,
  });

  final VoidCallback onSwitchToStandard;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningAmberBg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: AppColors.warningAmber.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.satellite_alt_rounded,
            size: 18,
            color: AppColors.warningAmber,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Satellite imagery unavailable. Configure a licensed SATELLITE_TILE_URL via --dart-define.',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.warningAmber,
              ),
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            onPressed: onSwitchToStandard,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.deepForest,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Standard',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
