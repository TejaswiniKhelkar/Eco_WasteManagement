import 'package:flutter/material.dart';

import '../../models/incident_operations_models.dart';
import '../../theme/app_theme.dart';
import '../../utils/waste_report_styles.dart';
import '../design_system/design_system.dart';

/// Displays the chronological incident lifecycle & verification audit trail
/// from `public.report_status_history`.
class StatusHistoryCard extends StatelessWidget {
  const StatusHistoryCard({
    super.key,
    required this.entries,
  });

  final List<IncidentStatusHistoryEntry> entries;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      key: const ValueKey('status_history_card'),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.history_rounded,
                size: 19,
                color: AppColors.primaryGreen,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Status & Verification Audit Trail',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (entries.isEmpty)
            const Text(
              'No status history recorded yet.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            )
          else
            Column(
              children: [
                for (var i = 0; i < entries.length; i++)
                  _HistoryTimelineItem(
                    entry: entries[i],
                    isLast: i == entries.length - 1,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _HistoryTimelineItem extends StatelessWidget {
  const _HistoryTimelineItem({
    required this.entry,
    required this.isLast,
  });

  final IncidentStatusHistoryEntry entry;
  final bool isLast;

  String _formatDateTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month}/${dt.year} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final style = WasteReportStyles.statusStyle(entry.toStatus);
    final transitionTitle = entry.fromStatus == null
        ? style.label
        : '${entry.fromStatus!.label} → ${style.label}';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: style.background,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: style.foreground.withValues(alpha: 0.45),
                  ),
                ),
                child: Icon(style.icon, size: 13, color: style.foreground),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    color: AppColors.subtleDivider,
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : AppSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        transitionTitle,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (entry.actorRoleLabel != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.mintSurface,
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                          child: Text(
                            entry.actorRoleLabel!,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.deepForest,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDateTime(entry.createdAt),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  if (entry.note != null && entry.note!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      entry.note!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
