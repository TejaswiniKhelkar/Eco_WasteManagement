import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../config/supabase_config.dart';
import '../../models/report_waste_models.dart';
import '../../models/ward_geospatial_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Layered 3D GPS location card showing mini OpenStreetMap preview,
/// location confirmation, loading state, permission feedback, and
/// latitude/longitude readouts.
class LocationCaptureCard extends StatelessWidget {
  const LocationCaptureCard({
    super.key,
    required this.coordinates,
    required this.onCaptureLocation,
    this.isLoading = false,
    this.isResolvingAddress = false,
    this.isConfirmed = true,
    this.onConfirmLocation,
    this.errorMessage,
    this.isPermanentlyDenied = false,
    this.onOpenSettings,
    this.settingsActionLabel = 'Open Settings',
    this.mapTileProvider,
    this.isDetectingWard = false,
    this.wardDetectionResult,
  });

  final GpsCoordinates? coordinates;
  final VoidCallback onCaptureLocation;
  final bool isLoading;
  final bool isResolvingAddress;
  final bool isConfirmed;
  final VoidCallback? onConfirmLocation;
  final String? errorMessage;
  final bool isPermanentlyDenied;
  final VoidCallback? onOpenSettings;
  final String settingsActionLabel;
  final TileProvider? mapTileProvider;
  final bool isDetectingWard;
  final WardDetectionResult? wardDetectionResult;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final hasCoordinates = coordinates != null;

    final statusLabel = isLoading
        ? 'Locating...'
        : hasCoordinates
            ? 'GPS Locked'
            : 'Not Captured';

    final statusActive = isLoading || hasCoordinates;

    return EcoLayeredCard(
      borderRadius: AppRadii.xl,
      shadows: AppShadows.layeredCard,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: hasCoordinates
                      ? AppGradients.forestBadge3d
                      : const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Colors.white, AppColors.mintSurface],
                        ),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(
                    color: hasCoordinates
                        ? AppColors.emeraldGlow.withValues(alpha: 0.45)
                        : AppColors.softMintBorder,
                  ),
                ),
                child: Icon(
                  Icons.my_location_rounded,
                  size: 20,
                  color: hasCoordinates ? Colors.white : AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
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
              EcoGlassSurface(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                tintColor: statusActive
                    ? AppColors.mintSurface
                    : AppColors.scaffoldBackground,
                borderColor: statusActive
                    ? AppColors.softMintBorder
                    : AppColors.subtleDivider,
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
          AnimatedSwitcher(
            duration: disableAnimations ? Duration.zero : AppMotion.medium,
            switchInCurve: AppMotion.standardCurve,
            child: hasCoordinates
                ? _MiniMapPreview(
                    key: ValueKey<String>(
                      '${coordinates!.latitude}_${coordinates!.longitude}',
                    ),
                    coordinates: coordinates!,
                    tileProvider: mapTileProvider,
                  )
                : _MiniMapPlaceholder(
                    key: const ValueKey<String>('map_placeholder'),
                    isLoading: isLoading,
                  ),
          ),
          const SizedBox(height: 12),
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                gradient: AppGradients.mintHeroSurface,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.softMintBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.place_rounded,
                        size: 17,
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
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        isConfirmed
                            ? Icons.verified_rounded
                            : Icons.touch_app_outlined,
                        size: 15,
                        color: AppColors.primaryGreen,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          !isConfirmed
                              ? 'Confirm this pin to check authorities'
                              : isResolvingAddress
                                  ? 'GPS coordinates confirmed • resolving street name'
                                  : 'Location confirmed for waste report pin',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.deepForest,
                          ),
                        ),
                      ),
                      if (!isConfirmed && onConfirmLocation != null)
                        TextButton(
                          onPressed: onConfirmLocation,
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.deepForest,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Confirm Location',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
          if (hasCoordinates && !isLoading) ...[
            if (isDetectingWard || wardDetectionResult != null) ...[
              const SizedBox(height: 10),
              _DetectedWardStatusBanner(
                isDetecting: isDetectingWard,
                result: wardDetectionResult,
              ),
            ],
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
          EcoPressScale(
            listenOnly: true,
            child: SizedBox(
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
                    borderRadius: BorderRadius.circular(AppRadii.md),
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
          ),
        ],
      ),
    );
  }
}

class _MiniMapPreview extends StatelessWidget {
  const _MiniMapPreview({
    super.key,
    required this.coordinates,
    this.tileProvider,
  });

  final GpsCoordinates coordinates;
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(coordinates.latitude, coordinates.longitude);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.softMintBorder, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepForest.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.lg - 1),
        child: SizedBox(
          height: 138,
          width: double.infinity,
          child: Stack(
            children: [
              AbsorbPointer(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: point,
                    initialZoom: 16.0,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: SupabaseConfig.resolvedOsmTileUrl,
                      subdomains:
                          SupabaseConfig.resolvedOsmTileUrl.contains('{s}')
                              ? const ['a', 'b', 'c']
                              : const [],
                      userAgentPackageName: SupabaseConfig.resolvedOsmUserAgent,
                      maxNativeZoom: SupabaseConfig.osmMaxNativeZoom,
                      tileUpdateTransformer:
                          TileUpdateTransformers.ignoreTapEvents,
                      tileProvider: tileProvider ?? NetworkTileProvider(),
                    ),
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: point,
                          radius: (coordinates.accuracyMeters ?? 25)
                              .clamp(12, 80)
                              .toDouble(),
                          useRadiusInMeter: true,
                          color: AppColors.primaryGreen.withValues(alpha: 0.16),
                          borderColor:
                              AppColors.primaryGreen.withValues(alpha: 0.55),
                          borderStrokeWidth: 1.5,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: point,
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppGradients.forestBadge3d,
                              border: Border.all(
                                color: Colors.white,
                                width: 2.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.deepForest
                                      .withValues(alpha: 0.32),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.location_on_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 8,
                left: 8,
                child: EcoGlassSurface(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  tintColor: AppColors.glassWhite,
                  borderColor: AppColors.softMintBorder,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.map_rounded,
                        size: 13,
                        color: AppColors.primaryGreen,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Mini Map Preview',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.deepForest,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: 6,
                right: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text(
                      '© OSM',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMapPlaceholder extends StatelessWidget {
  const _MiniMapPlaceholder({
    super.key,
    required this.isLoading,
  });

  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 112,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.mintGlow, Color(0xFFE7F5ED)],
        ),
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.softMintBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.softMintBorder),
            ),
            child: Icon(
              isLoading ? Icons.gps_fixed_rounded : Icons.map_outlined,
              color: AppColors.primaryGreen,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              isLoading
                  ? 'Acquiring GPS signal for map preview...'
                  : 'Capture GPS location to preview map pin',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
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
        gradient: isActive
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white, AppColors.mintGlow],
              )
            : null,
        color: isActive ? null : AppColors.scaffoldBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive ? AppColors.softMintBorder : AppColors.subtleDivider,
        ),
        boxShadow: isActive
            ? [
                BoxShadow(
                  color: AppColors.deepForest.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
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

class _DetectedWardStatusBanner extends StatelessWidget {
  const _DetectedWardStatusBanner({
    required this.isDetecting,
    this.result,
  });

  final bool isDetecting;
  final WardDetectionResult? result;

  @override
  Widget build(BuildContext context) {
    if (isDetecting) {
      return Container(
        key: const ValueKey('ward_detecting_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.mintSurface,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: AppColors.softMintBorder),
        ),
        child: const Row(
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primaryGreen,
              ),
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Detecting municipal ward boundary...',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.deepForest,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final res = result;
    if (res == null) return const SizedBox.shrink();

    final isDetected = res.isDetected;
    final (IconData icon, Color bg, Color fg, String title, String subtitle) =
        switch (res.status) {
      WardDetectionStatus.detected => (
          Icons.account_balance_outlined,
          AppColors.mintSurface,
          AppColors.deepForest,
          'Detected ${res.level?.label ?? 'Ward'}: ${res.wardName}'
              '${res.wardCode != null && res.wardCode!.isNotEmpty ? ' (${res.wardCode})' : ''}',
          res.hierarchyPath ??
              (res.isAmbiguousOverlap
                  ? 'Overlapping boundaries detected; matched finest boundary.'
                  : 'Verified inside municipal boundary polygon.'),
        ),
      WardDetectionStatus.outsideBoundaries => (
          Icons.location_off_outlined,
          AppColors.warningAmberBg,
          AppColors.warningAmber,
          'Outside Registered Ward Boundaries',
          res.message ??
              'Location is outside registered municipal ward polygons; report will submit as unassigned ward.',
        ),
      WardDetectionStatus.unavailable => (
          Icons.layers_clear_outlined,
          const Color(0xFFF1F5F9),
          AppColors.textSecondary,
          'Ward Detection Unavailable',
          res.message ??
              'Municipal ward boundaries are not yet configured for this region.',
        ),
      WardDetectionStatus.invalidCoordinates || WardDetectionStatus.error => (
          Icons.info_outline_rounded,
          AppColors.warningAmberBg,
          AppColors.warningAmber,
          'Ward Lookup Incomplete',
          res.message ?? 'Report can still submit with valid GPS coordinates.',
        ),
    };

    return Container(
      key: ValueKey(
        isDetected ? 'ward_detected_banner' : 'ward_status_banner',
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color: fg.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 17, color: fg),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    height: 1.32,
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
