import 'package:flutter/material.dart';

import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';

/// Reusable location details card with latitude/longitude readouts and an
/// action button to open the report on the OpenStreetMap screen.
class ReportLocationDetailsCard extends StatelessWidget {
  const ReportLocationDetailsCard({
    super.key,
    required this.report,
    required this.onOpenOnMap,
  });

  final WasteReport report;
  final VoidCallback onOpenOnMap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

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
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.mintSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.softMintBorder),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  size: 20,
                  color: AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Location Details', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      report.locationLabel ?? 'Reported GPS Coordinates',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium,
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
                child: _CoordinateBox(
                  label: 'LATITUDE',
                  value: report.latitude.toStringAsFixed(6),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _CoordinateBox(
                  label: 'LONGITUDE',
                  value: report.longitude.toStringAsFixed(6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  AppColors.primaryGreen,
                  AppColors.deepForest,
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: AppColors.primaryButtonShadow,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onOpenOnMap,
                borderRadius: BorderRadius.circular(16),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.map_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          'Open on Map',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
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

class _CoordinateBox extends StatelessWidget {
  const _CoordinateBox({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.mintSurface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.softMintBorder),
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
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
                color: AppColors.deepForest,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
