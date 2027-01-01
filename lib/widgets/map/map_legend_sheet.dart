import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../../utils/waste_report_styles.dart';

/// Simple map legend explaining marker colors, status indicators, and the
/// current GPS location pin.
class MapLegendSheet extends StatelessWidget {
  const MapLegendSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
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
            Text('Map Legend', style: textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Pin colors indicate waste categories and status dots show report progress.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 18),
            Text('Location Marker', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.mintSurface,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.softMintBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Your current GPS location & accuracy ring',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.deepForest,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.mintSurface,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.softMintBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Center(
                      child: Text(
                        '4',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Cluster badge showing count of grouped canonical incidents (tap to zoom or list)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.deepForest,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text('Waste Categories', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in WasteCategory.values)
                  _LegendPill(
                    color: WasteReportStyles.categoryColor(category),
                    icon: category.icon,
                    label: category.label,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Report Status Dot', style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final status in WasteReportStatus.values)
                  _LegendPill(
                    color: WasteReportStyles.statusStyle(status).foreground,
                    background: WasteReportStyles.statusStyle(status).background,
                    icon: WasteReportStyles.statusStyle(status).icon,
                    label: status.label,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Active Heatmap Density', style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Aggregates active canonical incidents only (verified resolved spots are excluded).',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _LegendPill(
                  color: Color(0xFF2563EB),
                  icon: Icons.water_drop_outlined,
                  label: 'Low density',
                ),
                _LegendPill(
                  color: Color(0xFF16A34A),
                  icon: Icons.lens_blur_rounded,
                  label: 'Moderate density',
                ),
                _LegendPill(
                  color: Color(0xFFF59E0B),
                  icon: Icons.thermostat_rounded,
                  label: 'High density',
                ),
                _LegendPill(
                  color: Color(0xFFDC2626),
                  icon: Icons.whatshot_rounded,
                  label: 'Very high density',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendPill extends StatelessWidget {
  const _LegendPill({
    required this.color,
    required this.icon,
    required this.label,
    this.background,
  });

  final Color color;
  final IconData icon;
  final String label;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
