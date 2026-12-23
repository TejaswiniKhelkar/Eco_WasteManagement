import 'package:flutter/material.dart';

import '../models/home_models.dart';
import 'hotspot_card.dart';
import 'section_header.dart';

/// Responsive section presenting nearby waste hotspots.
class NearbyHotspotsSection extends StatelessWidget {
  const NearbyHotspotsSection({
    super.key,
    required this.hotspots,
    required this.onViewMapTap,
    required this.onHotspotTap,
  });

  final List<WasteHotspot> hotspots;
  final VoidCallback onViewMapTap;
  final ValueChanged<WasteHotspot> onHotspotTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Nearby Waste Hotspots',
          badgeText: '${hotspots.length} active',
          subtitle: 'Live community alerts around your district',
          actionLabel: 'View Map',
          onActionTap: onViewMapTap,
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            // Use a multi-column row on tablet/desktop and smooth horizontal
            // cards on compact mobile screens to keep vertical rhythm tight.
            if (constraints.maxWidth >= 720) {
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < hotspots.length; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      Expanded(
                        child: HotspotCard(
                          hotspot: hotspots[i],
                          onTap: () => onHotspotTap(hotspots[i]),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }

            final cardWidth = (constraints.maxWidth * 0.82).clamp(260.0, 305.0);

            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < hotspots.length; i++) ...[
                      if (i > 0) const SizedBox(width: 14),
                      SizedBox(
                        width: cardWidth,
                        child: HotspotCard(
                          hotspot: hotspots[i],
                          onTap: () => onHotspotTap(hotspots[i]),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
