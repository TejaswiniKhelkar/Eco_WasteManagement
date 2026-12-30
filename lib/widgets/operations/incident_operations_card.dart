import 'package:flutter/material.dart';

import '../../models/incident_operations_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';
import '../reports/waste_report_badges.dart';

/// Compact operational card for a canonical waste incident shared across the
/// Municipal Authority Dashboard and Collection Team Workspace.
class IncidentOperationsCard extends StatelessWidget {
  const IncidentOperationsCard({
    super.key,
    required this.incident,
    required this.onTap,
    this.onOpenMap,
    this.actionLabel,
  });

  final OperationalIncident incident;
  final VoidCallback onTap;
  final VoidCallback? onOpenMap;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    final res = incident.resolution;

    return EcoLayeredCard(
      key: ValueKey('op_incident_card_${incident.incidentId}'),
      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
      borderRadius: AppRadii.lg,
      showBottomBevel: false,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              WasteCategoryBadge(category: incident.category),
              WasteReportStatusBadge(status: incident.status),
              if (res.verificationStatus != CleanupVerificationStatus.none)
                _VerificationBadge(status: res.verificationStatus),
              _ReportCountPill(count: incident.reportCount),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            incident.displayLocation,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (incident.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              incident.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                height: 1.38,
              ),
            ),
          ],
          if (res.isRejected &&
              res.rejectionReason != null &&
              res.rejectionReason!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.alertCoralBg,
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
              child: Text(
                'Rejection reason: ${res.rejectionReason}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.alertCoral,
                ),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      incident.hasAssignedTeam
                          ? Icons.local_shipping_outlined
                          : Icons.assignment_late_outlined,
                      size: 15,
                      color: incident.hasAssignedTeam
                          ? AppColors.primaryGreen
                          : AppColors.warningAmber,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        incident.hasAssignedTeam
                            ? (incident.assignedTeamName ?? 'Assigned Team')
                            : 'Unassigned team',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: incident.hasAssignedTeam
                              ? AppColors.deepForest
                              : AppColors.warningAmber,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (onOpenMap != null)
                      TextButton.icon(
                        key: ValueKey('op_card_map_${incident.incidentId}'),
                        onPressed: onOpenMap,
                        icon: const Icon(Icons.map_outlined, size: 15),
                        label: const Text('Map'),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                        ),
                      ),
                    FilledButton.tonal(
                      onPressed: onTap,
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                      ),
                      child: Text(actionLabel ?? 'Manage'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VerificationBadge extends StatelessWidget {
  const _VerificationBadge({required this.status});

  final CleanupVerificationStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (status) {
      CleanupVerificationStatus.pending => (
          AppColors.warningAmberBg,
          AppColors.warningAmber,
          Icons.hourglass_top_rounded,
        ),
      CleanupVerificationStatus.verified => (
          AppColors.softMint,
          AppColors.deepForest,
          Icons.verified_rounded,
        ),
      CleanupVerificationStatus.rejected => (
          AppColors.alertCoralBg,
          AppColors.alertCoral,
          Icons.cancel_outlined,
        ),
      CleanupVerificationStatus.none => (
          const Color(0xFFF1F5F9),
          AppColors.textSecondary,
          Icons.remove_circle_outline,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportCountPill extends StatelessWidget {
  const _ReportCountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        '$count ${count == 1 ? 'report' : 'reports'}',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}
