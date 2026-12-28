import 'package:flutter/material.dart';

import '../models/home_models.dart';
import 'section_header.dart';
import 'waste_tip_card.dart';

/// Responsive section presenting curated waste management and recycling tips.
class WasteTipsSection extends StatelessWidget {
  const WasteTipsSection({
    super.key,
    required this.tips,
    required this.bookmarkedTipIds,
    required this.onToggleBookmark,
    required this.onTipTap,
    this.onViewGuideTap,
  });

  final List<WasteTip> tips;
  final Set<String> bookmarkedTipIds;
  final ValueChanged<String> onToggleBookmark;
  final ValueChanged<WasteTip> onTipTap;
  final VoidCallback? onViewGuideTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Waste Management Tips',
          subtitle: 'Simple daily habits that boost neighborhood recycling',
          actionLabel: onViewGuideTap != null ? 'Segregation Guide' : null,
          onActionTap: onViewGuideTap,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 720) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < tips.length; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      Expanded(
                        child: WasteTipCard(
                          tip: tips[i],
                          isBookmarked: bookmarkedTipIds.contains(tips[i].id),
                          onBookmarkTap: () => onToggleBookmark(tips[i].id),
                          onTap: () => onTipTap(tips[i]),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }

            return Column(
              children: [
                for (var i = 0; i < tips.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  WasteTipCard(
                    tip: tips[i],
                    isBookmarked: bookmarkedTipIds.contains(tips[i].id),
                    onBookmarkTap: () => onToggleBookmark(tips[i].id),
                    onTap: () => onTipTap(tips[i]),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}
