import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';

/// Reusable GPS location card showing capture action, loading state,
/// permission error feedback, and latitude/longitude readouts.
class LocationCaptureCard extends StatelessWidget {
  const LocationCaptureCard({
    super.key,
    required this.coordinates,
    required this.onCaptureLocation,
    this.isLoading = false,
    this.isResolvingAddress = false,
    this.errorMessage,
    this.isPermanentlyDenied = false,
    this.onOpenSettings,
    this.settingsActionLabel = 'Open Settings',
  });

  final GpsCoordinates? coordinates;
  final VoidCallback onCaptureLocation;
  final bool isLoading;
  final bool isResolvingAddress;
  final String? errorMessage;
  final bool isPermanentlyDenied;
  final VoidCallback? onOpenSettings;
  final String settingsActionLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final hasCoordinates = coordinates != null;

    final statusLabel = isLoading
        ? 'Locating...'
        : hasCoordinates
            ? 'GPS Locked'
            : 'Not Captured';

    final statusActive = isLoading || hasCoordinates;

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
                      isLoading
                          ? 'Requesting permission & reading GPS signal...'
                          : hasCoordinates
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
                  color: statusActive
                      ? AppColors.mintSurface
                      : AppColors.scaffoldBackground,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: statusActive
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
                        color: statusActive
                            ? AppColors.primaryGreen
                            : AppColors.textMuted,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusActive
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
          if (hasCoordinates) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.subtleDivider),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.place_outlined,
                    size: 16,
                    color: AppColors.primaryGreen,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isResolvingAddress
                          ? 'Looking up street address...'
                          : (coordinates!.address ??
                              'Address unavailable offline • GPS coordinates saved'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (errorMessage != null && !isLoading) ...[
            const SizedBox(height: 12),
            _PermissionFeedbackBanner(
              message: errorMessage!,
              isSevere: isPermanentlyDenied,
              onOpenSettings: onOpenSettings,
              settingsActionLabel: settingsActionLabel,
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: isLoading ? null : onCaptureLocation,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.deepForest,
                backgroundColor: AppColors.mintSurface,
                disabledBackgroundColor: AppColors.mintSurface.withValues(
                  alpha: 0.65,
                ),
                side: const BorderSide(color: AppColors.softMintBorder),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppColors.primaryGreen,
                      ),
                    )
                  : Icon(
                      hasCoordinates
                          ? Icons.refresh_rounded
                          : Icons.my_location_rounded,
                      size: 19,
                      color: AppColors.primaryGreen,
                    ),
              label: Text(
                isLoading
                    ? 'Fetching GPS Location...'
                    : hasCoordinates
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

class _PermissionFeedbackBanner extends StatelessWidget {
  const _PermissionFeedbackBanner({
    required this.message,
    required this.isSevere,
    required this.onOpenSettings,
    required this.settingsActionLabel,
  });

  final String message;
  final bool isSevere;
  final VoidCallback? onOpenSettings;
  final String settingsActionLabel;

  @override
  Widget build(BuildContext context) {
    final background =
        isSevere ? AppColors.alertCoralBg : AppColors.warningAmberBg;
    final foreground =
        isSevere ? AppColors.alertCoral : AppColors.warningAmber;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isSevere
                    ? Icons.location_off_rounded
                    : Icons.info_outline_rounded,
                size: 18,
                color: foreground,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (onOpenSettings != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onOpenSettings,
                style: TextButton.styleFrom(
                  foregroundColor: foreground,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  settingsActionLabel,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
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
