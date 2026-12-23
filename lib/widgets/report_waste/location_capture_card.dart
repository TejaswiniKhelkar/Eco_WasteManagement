import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';

/// Reusable GPS location card showing capture action and latitude/longitude readouts.
class LocationCaptureCard extends StatelessWidget {
  const LocationCaptureCard({
    super.key,
    required this.coordinates,
    required this.onCaptureLocation,
  });

  final GpsCoordinates? coordinates;
  final VoidCallback onCaptureLocation;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasCoordinates = coordinates != null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('GPS Location', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      hasCoordinates
                          ? (coordinates!.areaLabel ?? 'Coordinates locked')
                          : 'Pinpoint exact coordinates for pickup teams',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: hasCoordinates
                      ? AppColors.mintSurface
                      : AppColors.scaffoldBackground,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: hasCoordinates
                        ? AppColors.softMintBorder
                        : AppColors.subtleDivider,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: hasCoordinates
                            ? AppColors.primaryGreen
                            : AppColors.textMuted,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      hasCoordinates ? 'GPS Locked' : 'Not Captured',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: hasCoordinates
                            ? AppColors.deepForest
                            : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _CoordinateTile(
                  label: 'LATITUDE',
                  value: coordinates?.formattedLatitude ?? '--.------',
                  isActive: hasCoordinates,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _CoordinateTile(
                  label: 'LONGITUDE',
                  value: coordinates?.formattedLongitude ?? '--.------',
                  isActive: hasCoordinates,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onCaptureLocation,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.deepForest,
                backgroundColor: AppColors.mintSurface,
                side: const BorderSide(color: AppColors.softMintBorder),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: Icon(
                hasCoordinates
                    ? Icons.refresh_rounded
                    : Icons.my_location_rounded,
                size: 19,
                color: AppColors.primaryGreen,
              ),
              label: Text(
                hasCoordinates
                    ? 'Refresh GPS Location'
                    : 'Capture Current GPS Location',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoordinateTile extends StatelessWidget {
  const _CoordinateTile({
    required this.label,
    required this.value,
    required this.isActive,
  });

  final String label;
  final String value;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: isActive ? const Color(0xFFF4FBF7) : AppColors.scaffoldBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive ? AppColors.softMintBorder : AppColors.subtleDivider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: isActive ? AppColors.deepForest : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
