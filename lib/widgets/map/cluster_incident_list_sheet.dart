import 'package:flutter/material.dart';

import '../../models/map_cluster_models.dart';
import '../../models/map_viewport_models.dart';
import '../../theme/app_theme.dart';
import '../../utils/report_formatters.dart';
import '../../utils/waste_report_styles.dart';

/// Compact bottom sheet displayed when a cluster cannot be split further
/// cleanly (such as coincident spots or high zoom), listing each real
/// canonical incident without merging records.
class ClusterIncidentListSheet extends StatelessWidget {
  const ClusterIncidentListSheet({
    super.key,
    required this.cluster,
    required this.onSelectIncident,
    this.onZoomIn,
  });

  final IncidentMapCluster cluster;
  final ValueChanged<WasteIncidentMarkerItem> onSelectIncident;
  final VoidCallback? onZoomIn;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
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
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${cluster.incidentCount} Nearby Incidents',
                        style: textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${cluster.activeCount} active • ${cluster.resolvedCount} resolved',
                        style: textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
                if (onZoomIn != null)
                  OutlinedButton.icon(
                    onPressed: onZoomIn,
                    icon: const Icon(Icons.zoom_in_rounded, size: 18),
                    label: const Text('Zoom'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: cluster.incidents.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final item = cluster.incidents[index];
                  final categoryColor =
                      WasteReportStyles.categoryColor(item.category);
                  final statusStyle =
                      WasteReportStyles.statusStyle(item.status);
                  final dateText = item.reportedAt != null
                      ? ReportFormatters.formatDateTime(item.reportedAt!)
                      : null;

                  return Material(
                    color: AppColors.scaffoldBackground,
                    borderRadius: BorderRadius.circular(AppRadii.md),
                    child: InkWell(
                      onTap: () => onSelectIncident(item),
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadii.md),
                          border: Border.all(color: AppColors.subtleDivider),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: categoryColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                item.category.icon,
                                size: 18,
                                color: categoryColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.addressText ?? item.category.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      item.category.label,
                                      if (item.reportCount > 1)
                                        '${item.reportCount} reports',
                                      ?dateText,
                                    ].join(' • '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: statusStyle.background,
                                borderRadius: BorderRadius.circular(
                                  AppRadii.pill,
                                ),
                              ),
                              child: Text(
                                item.status.label,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: statusStyle.foreground,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
