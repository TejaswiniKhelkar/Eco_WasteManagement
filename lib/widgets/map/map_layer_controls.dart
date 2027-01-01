import 'package:flutter/material.dart';

import '../../models/map_viewport_models.dart';
import '../../theme/app_theme.dart';

/// Base map tile layer options for [MapScreen].
enum MapBaseLayer {
  standard('Standard'),
  satellite('Satellite');

  const MapBaseLayer(this.label);

  final String label;
}

/// Compact toolbar for switching between Standard OpenStreetMap and Satellite
/// layers, opening the backend-aligned status filter sheet, and viewing the legend.
class MapLayerControls extends StatelessWidget {
  const MapLayerControls({
    super.key,
    required this.baseLayer,
    required this.statusFilter,
    required this.onSelectBaseLayer,
    this.onOpenStatusFilter,
    required this.onOpenLegend,
    this.showHeatmap = false,
    this.onToggleHeatmap,
    this.enableClustering = true,
    this.onToggleClustering,
    this.showWardBoundaries = false,
    this.onToggleWardBoundaries,
  });

  final MapBaseLayer baseLayer;
  final MapStatusFilter statusFilter;
  final ValueChanged<MapBaseLayer> onSelectBaseLayer;
  final VoidCallback? onOpenStatusFilter;
  final VoidCallback onOpenLegend;
  final bool showHeatmap;
  final VoidCallback? onToggleHeatmap;
  final bool enableClustering;
  final VoidCallback? onToggleClustering;
  final bool showWardBoundaries;
  final VoidCallback? onToggleWardBoundaries;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 6,
        runSpacing: 5,
        children: [
          _ControlChip(
            icon: Icons.map_outlined,
            label: 'Standard',
            isSelected: baseLayer == MapBaseLayer.standard,
            onTap: () => onSelectBaseLayer(MapBaseLayer.standard),
          ),
          _ControlChip(
            icon: Icons.satellite_alt_rounded,
            label: 'Satellite',
            isSelected: baseLayer == MapBaseLayer.satellite,
            onTap: () => onSelectBaseLayer(MapBaseLayer.satellite),
          ),
          if (onToggleClustering != null)
            _ControlChip(
              icon: Icons.workspaces_rounded,
              label: 'Cluster',
              isSelected: enableClustering,
              onTap: onToggleClustering!,
            ),
          if (onToggleHeatmap != null)
            _ControlChip(
              icon: Icons.thermostat_rounded,
              label: 'Heatmap',
              isSelected: showHeatmap,
              selectedColor: AppColors.alertCoral,
              onTap: onToggleHeatmap!,
            ),
          if (onToggleWardBoundaries != null)
            _ControlChip(
              icon: Icons.pentagon_outlined,
              label: 'Wards',
              isSelected: showWardBoundaries,
              onTap: onToggleWardBoundaries!,
            ),
          if (onOpenStatusFilter != null)
            _ControlChip(
              icon: Icons.filter_list_rounded,
              label: statusFilter.chipLabel,
              isSelected: !statusFilter.isDefault,
              onTap: onOpenStatusFilter!,
            ),
          _ControlChip(
            icon: Icons.info_outline_rounded,
            label: 'Legend',
            isSelected: false,
            onTap: onOpenLegend,
          ),
        ],
      ),
    );
  }
}

class _ControlChip extends StatelessWidget {
  const _ControlChip({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.selectedColor = AppColors.deepForest,
  });

  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Color selectedColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? selectedColor
          : Colors.white.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(
              color: isSelected
                  ? selectedColor
                  : AppColors.softMintBorder,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected ? Colors.white : AppColors.deepForest,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
