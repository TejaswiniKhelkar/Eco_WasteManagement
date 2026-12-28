import 'package:flutter/material.dart';

/// Waste segregation categories supported by the EcoCycle guidance module.
enum SegregationCategory {
  wetWaste(
    id: 'wet_waste',
    label: 'Wet Waste',
    binLabel: 'Green Bin',
    icon: Icons.water_drop_outlined,
    accentColor: Color(0xFF15803D),
    tintColor: Color(0xFFDCFCE7),
  ),
  dryWaste(
    id: 'dry_waste',
    label: 'Dry Waste',
    binLabel: 'Blue Bin',
    icon: Icons.inventory_2_outlined,
    accentColor: Color(0xFF1D4ED8),
    tintColor: Color(0xFFDBEAFE),
  ),
  plasticWaste(
    id: 'plastic_waste',
    label: 'Plastic Waste',
    binLabel: 'Blue Recyclables Bin',
    icon: Icons.local_drink_outlined,
    accentColor: Color(0xFF0284C7),
    tintColor: Color(0xFFE0F2FE),
  ),
  eWaste(
    id: 'e_waste',
    label: 'E-Waste',
    binLabel: 'Certified E-Waste Drop-off',
    icon: Icons.devices_other_rounded,
    accentColor: Color(0xFF7C3AED),
    tintColor: Color(0xFFEDE9FE),
  ),
  hazardousWaste(
    id: 'hazardous_waste',
    label: 'Hazardous Waste',
    binLabel: 'Red / Hazardous Drop-off',
    icon: Icons.warning_amber_rounded,
    accentColor: Color(0xFFDC2626),
    tintColor: Color(0xFFFEE2E2),
  ),
  organicWaste(
    id: 'organic_waste',
    label: 'Organic Waste',
    binLabel: 'Compost / Green Bin',
    icon: Icons.compost_rounded,
    accentColor: Color(0xFF1B8A5A),
    tintColor: Color(0xFFE9F7EF),
  );

  const SegregationCategory({
    required this.id,
    required this.label,
    required this.binLabel,
    required this.icon,
    required this.accentColor,
    required this.tintColor,
  });

  final String id;
  final String label;
  final String binLabel;
  final IconData icon;
  final Color accentColor;
  final Color tintColor;
}

/// Complete waste segregation, disposal, recycling, composting, and safety guide.
@immutable
class SegregationGuideItem {
  const SegregationGuideItem({
    required this.category,
    required this.tagline,
    required this.examples,
    required this.disposalMethod,
    required this.disposalSteps,
    required this.recyclingPossibilities,
    required this.isRecyclable,
    required this.safetyPrecautions,
    this.compostingGuidance,
  });

  final SegregationCategory category;
  final String tagline;
  final List<String> examples;
  final String disposalMethod;
  final List<String> disposalSteps;
  final String recyclingPossibilities;
  final bool isRecyclable;
  final String? compostingGuidance;
  final List<String> safetyPrecautions;

  bool get isCompostable =>
      compostingGuidance != null && compostingGuidance!.trim().isNotEmpty;
}

/// Filter and search parameters for browsing waste segregation guides.
@immutable
class SegregationGuideQuery {
  const SegregationGuideQuery({
    this.searchQuery = '',
    this.category,
  });

  final String searchQuery;
  final SegregationCategory? category;

  String get normalizedSearch => searchQuery.trim().toLowerCase();

  bool get hasActiveFilters => normalizedSearch.isNotEmpty || category != null;

  SegregationGuideQuery copyWith({
    String? searchQuery,
    SegregationCategory? category,
    bool clearCategory = false,
  }) {
    return SegregationGuideQuery(
      searchQuery: searchQuery ?? this.searchQuery,
      category: clearCategory ? null : (category ?? this.category),
    );
  }

  SegregationGuideQuery cleared() => const SegregationGuideQuery();
}
