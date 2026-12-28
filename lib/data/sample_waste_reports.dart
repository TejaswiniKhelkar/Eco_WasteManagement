import '../models/report_waste_models.dart';
import '../models/waste_report.dart';

/// Realistic local sample waste reports decoupled from UI widgets.
///
/// Replace or supplement with API/database data once backend services are added.
abstract final class SampleWasteReports {
  static final List<WasteReport> items = <WasteReport>[
    WasteReport(
      id: 'RPT-1042',
      category: WasteCategory.plastic,
      description:
          'Overflowing plastic bottles and packaging piled beside the north pedestrian gate bin.',
      imagePath: 'sample://oakwood_plastic_bottles.jpg',
      latitude: 12.973850,
      longitude: 77.596120,
      reportedAt: DateTime(2026, 12, 24, 9, 45),
      status: WasteReportStatus.submitted,
      locationLabel: 'Oakwood Park North Gate',
    ),
    WasteReport(
      id: 'RPT-1041',
      category: WasteCategory.organic,
      description:
          'Compostable vegetable market scraps left outside the central plaza collection point.',
      imagePath: 'sample://farmers_market_organic.jpg',
      latitude: 12.969820,
      longitude: 77.591940,
      reportedAt: DateTime(2026, 12, 24, 8, 20),
      status: WasteReportStatus.inProgress,
      locationLabel: '5th Ave Farmers Market',
    ),
    WasteReport(
      id: 'RPT-1040',
      category: WasteCategory.eWaste,
      description:
          'Discarded power strips, broken charger cables, and an old router near the metro kiosk.',
      imagePath: 'sample://metro_ewaste_drop.jpg',
      latitude: 12.974610,
      longitude: 77.591280,
      reportedAt: DateTime(2026, 12, 23, 17, 10),
      status: WasteReportStatus.underReview,
      locationLabel: 'Greenwood Metro Plaza',
    ),
    WasteReport(
      id: 'RPT-1039',
      category: WasteCategory.paper,
      description:
          'Wet cardboard cartons and office paper stacks waiting near the library recycling bay.',
      imagePath: null,
      latitude: 12.968940,
      longitude: 77.597350,
      reportedAt: DateTime(2026, 12, 23, 14, 30),
      status: WasteReportStatus.resolved,
      locationLabel: 'Civic Library East Lane',
    ),
    WasteReport(
      id: 'RPT-1038',
      category: WasteCategory.other,
      description:
          'Mixed renovation debris and broken ceramic planters placed along the trailhead curb.',
      imagePath: 'sample://riverside_mixed_debris.jpg',
      latitude: 12.971150,
      longitude: 77.598810,
      reportedAt: DateTime(2026, 12, 22, 11, 5),
      status: WasteReportStatus.inProgress,
      locationLabel: 'Riverside Trailhead',
    ),
  ];
}
