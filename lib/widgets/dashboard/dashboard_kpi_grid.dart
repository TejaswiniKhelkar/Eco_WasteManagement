import 'package:flutter/material.dart';

import '../../models/cleanliness_dashboard_models.dart';
import '../../models/waste_report.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Displays canonical incident KPIs separately from raw citizen report totals
/// and surfaces unassigned-ward incidents explicitly when permitted.
class DashboardKpiGrid extends StatelessWidget {
  const DashboardKpiGrid({
    super.key,
    required this.summary,
    this.selectedStatus,
    this.onStatusSelected,
  });

  final OverallCleanlinessSummary summary;
  final WasteReportStatus? selectedStatus;
  final ValueChanged<WasteReportStatus?>? onStatusSelected;

  @override
  Widget build(BuildContext context) {
    final tiles = <_KpiItem>[
      _KpiItem(
        key: const ValueKey('kpi_total_incidents'),
        label: 'Total Canonical Incidents',
        value: '${summary.totalIncidents}',
        subtitle: '${summary.totalWards} authorized ${summary.totalWards == 1 ? 'ward' : 'wards'}',
        icon: Icons.layers_rounded,
        accent: AppColors.deepForest,
        bg: AppColors.mintSurface,
        status: null,
      ),
      _KpiItem(
        key: const ValueKey('kpi_active_incidents'),
        label: 'Active Incidents',
        value: '${summary.activeIncidents}',
        subtitle: '${summary.submittedIncidents} newly submitted',
        icon: Icons.warning_amber_rounded,
        accent: AppColors.warningAmber,
        bg: AppColors.warningAmberBg,
        status: WasteReportStatus.submitted,
      ),
      _KpiItem(
        key: const ValueKey('kpi_under_review'),
        label: 'Under Review',
        value: '${summary.underReviewIncidents}',
        subtitle: 'Awaiting dispatch',
        icon: Icons.manage_search_rounded,
        accent: const Color(0xFF2563EB),
        bg: const Color(0xFFDBEAFE),
        status: WasteReportStatus.underReview,
      ),
      _KpiItem(
        key: const ValueKey('kpi_in_progress'),
        label: 'In Progress',
        value: '${summary.inProgressIncidents}',
        subtitle: 'Collection active',
        icon: Icons.local_shipping_outlined,
        accent: AppColors.infoTeal,
        bg: AppColors.infoTealBg,
        status: WasteReportStatus.inProgress,
      ),
      _KpiItem(
        key: const ValueKey('kpi_verified_resolved'),
        label: 'Verified Resolved',
        value: '${summary.verifiedResolvedIncidents}',
        subtitle: summary.unverifiedResolvedIncidents > 0
            ? '${summary.unverifiedResolvedIncidents} awaiting authority verification'
            : 'Authority-verified cleanups',
        icon: Icons.verified_rounded,
        accent: AppColors.primaryGreen,
        bg: AppColors.softMint,
        status: WasteReportStatus.resolved,
      ),
      _KpiItem(
        key: const ValueKey('kpi_citizen_reports'),
        label: 'Total Citizen Reports',
        value: '${summary.totalCitizenReports}',
        subtitle: 'Citizen submissions (distinct from canonical incidents)',
        icon: Icons.groups_2_outlined,
        accent: AppColors.textSecondary,
        bg: const Color(0xFFF1F5F9),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = width >= 920 ? 3 : (width >= 520 ? 2 : 2);
            const spacing = AppSpacing.sm;
            final tileWidth =
                (width - (spacing * (columns - 1))) / columns;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final tile in tiles)
                  SizedBox(
                    width: tileWidth,
                    child: _KpiTile(
                      item: tile,
                      selected: tile.status != null &&
                          selectedStatus == tile.status,
                      onTap: tile.status != null && onStatusSelected != null
                          ? () => onStatusSelected!(
                                selectedStatus == tile.status
                                    ? null
                                    : tile.status,
                              )
                          : null,
                    ),
                  ),
              ],
            );
          },
        ),
        if (summary.unassignedIncidents > 0) ...[
          const SizedBox(height: AppSpacing.sm),
          EcoLayeredCard(
            key: const ValueKey('unassigned_ward_banner'),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            borderRadius: AppRadii.md,
            borderColor: AppColors.warningAmber.withValues(alpha: 0.35),
            gradient: const LinearGradient(
              colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
            ),
            showBottomBevel: false,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.location_off_outlined,
                    size: 20,
                    color: AppColors.warningAmber,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${summary.unassignedIncidents} unassigned-ward ${summary.unassignedIncidents == 1 ? 'incident' : 'incidents'}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${summary.unassignedCitizenReports} citizen ${summary.unassignedCitizenReports == 1 ? 'report lacks' : 'reports lack'} ward polygon mapping. Tracked separately without fabricating ward boundaries.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _KpiItem {
  const _KpiItem({
    required this.key,
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.bg,
    this.status,
  });

  final Key key;
  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final Color bg;
  final WasteReportStatus? status;
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.item,
    required this.selected,
    this.onTap,
  });

  final _KpiItem item;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      key: item.key,
      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
      borderRadius: AppRadii.lg,
      borderColor: selected ? item.accent : AppColors.softMintBorder,
      showBottomBevel: false,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: item.bg,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
                child: Icon(item.icon, size: 18, color: item.accent),
              ),
              const Spacer(),
              if (selected)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: item.accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Text(
                    'Filtered',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: item.accent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            item.value,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            item.label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.deepForest,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            item.subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColors.textMuted,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}
