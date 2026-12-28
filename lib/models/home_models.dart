import 'package:flutter/material.dart';

enum HotspotSeverity {
  high,
  moderate,
  low,
}

@immutable
class CleanlinessMetric {
  const CleanlinessMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;
}

@immutable
class CleanlinessOverview {
  const CleanlinessOverview({
    required this.zoneName,
    required this.score,
    required this.statusLabel,
    required this.trendLabel,
    required this.summary,
    required this.metrics,
  });

  final String zoneName;
  final int? score;
  final String statusLabel;
  final String trendLabel;
  final String summary;
  final List<CleanlinessMetric> metrics;

  bool get hasVerifiedScore => score != null;
}

@immutable
class WasteHotspot {
  const WasteHotspot({
    required this.id,
    required this.title,
    required this.area,
    required this.distance,
    required this.wasteType,
    required this.reportedAgo,
    required this.severity,
    required this.icon,
  });

  final String id;
  final String title;
  final String area;
  final String distance;
  final String wasteType;
  final String reportedAgo;
  final HotspotSeverity severity;
  final IconData icon;
}

@immutable
class WasteTip {
  const WasteTip({
    required this.id,
    required this.category,
    required this.title,
    required this.description,
    required this.readTime,
    required this.icon,
  });

  final String id;
  final String category;
  final String title;
  final String description;
  final String readTime;
  final IconData icon;
}

/// Static placeholder data used to render the EcoCycle home screen UI.
abstract final class EcoCycleSampleData {
  static const cleanlinessOverview = CleanlinessOverview(
    zoneName: 'Greenwood District',
    score: null,
    statusLabel: 'Score Unavailable',
    trendLabel: 'Awaiting Verified Data',
    summary:
        'Cleanliness percentage will appear once verified incident data is available.',
    metrics: [
      CleanlinessMetric(
        label: 'Verified',
        value: '--',
        icon: Icons.verified_outlined,
      ),
      CleanlinessMetric(
        label: 'Resolved',
        value: '--',
        icon: Icons.check_circle_outline_rounded,
      ),
      CleanlinessMetric(
        label: 'Pending',
        value: '--',
        icon: Icons.hourglass_empty_rounded,
      ),
    ],
  );

  static const nearbyHotspots = <WasteHotspot>[
    WasteHotspot(
      id: 'h1',
      title: 'Oakwood Park North Gate',
      area: 'Sector 4 • Public Bin #12',
      distance: '320 m',
      wasteType: 'Overflowing Mixed Bin',
      reportedAgo: '14m ago',
      severity: HotspotSeverity.high,
      icon: Icons.delete_sweep_rounded,
    ),
    WasteHotspot(
      id: 'h2',
      title: '5th Ave Farmers Market',
      area: 'Central Plaza • Lane B',
      distance: '650 m',
      wasteType: 'Organic & Packaging',
      reportedAgo: '42m ago',
      severity: HotspotSeverity.moderate,
      icon: Icons.compost_rounded,
    ),
    WasteHotspot(
      id: 'h3',
      title: 'Riverside Jogging Trail',
      area: 'East Embankment',
      distance: '1.1 km',
      wasteType: 'Plastic Bottles Cluster',
      reportedAgo: '1h ago',
      severity: HotspotSeverity.low,
      icon: Icons.local_drink_rounded,
    ),
  ];

  static const wasteTips = <WasteTip>[
    WasteTip(
      id: 't1',
      category: 'Sorting',
      title: 'Rinse & dry recyclables first',
      description:
          'Quickly rinsing food containers prevents contamination and keeps entire paper batches recyclable.',
      readTime: '1 min tip',
      icon: Icons.water_drop_outlined,
    ),
    WasteTip(
      id: 't2',
      category: 'Composting',
      title: 'Balance greens and browns',
      description:
          'Pair kitchen scraps with dry leaves or shredded cardboard to cut odor and speed up rich compost.',
      readTime: '2 min tip',
      icon: Icons.eco_outlined,
    ),
    WasteTip(
      id: 't3',
      category: 'E-Waste',
      title: 'Never bin lithium batteries',
      description:
          'Drop old power banks and batteries at certified EcoCycle e-waste kiosks to prevent bin fires.',
      readTime: '1 min tip',
      icon: Icons.battery_charging_full_rounded,
    ),
  ];
}
