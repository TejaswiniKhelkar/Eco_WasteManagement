import 'package:flutter/material.dart';

import '../../models/map_cluster_models.dart';
import '../../theme/app_theme.dart';

/// Emerald-green circular cluster marker displaying the count of canonical
/// physical incidents grouped at the current zoom level.
class IncidentClusterMarker extends StatelessWidget {
  const IncidentClusterMarker({
    super.key,
    required this.cluster,
    required this.onTap,
  });

  final IncidentMapCluster cluster;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final baseColor = cluster.activeCount > 0
        ? AppColors.primaryGreen
        : AppColors.deepForest;

    return Semantics(
      button: true,
      label:
          '${cluster.incidentCount} waste incidents in this cluster, ${cluster.activeCount} active',
      child: GestureDetector(
        onTap: onTap,
        child: Tooltip(
          message:
              '${cluster.incidentCount} incidents (${cluster.activeCount} active)',
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.92, end: 1.0),
            duration: disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: baseColor.withValues(alpha: 0.22),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.92),
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: baseColor.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: baseColor,
                    border: Border.all(color: Colors.white, width: 2.2),
                  ),
                  child: Center(
                    child: Text(
                      '${cluster.incidentCount}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
