import '../data/segregation_guide_data.dart';
import '../models/segregation_guide.dart';

/// Service abstraction for retrieving and filtering waste segregation guides.
abstract interface class SegregationGuideService {
  Future<List<SegregationGuideItem>> fetchGuides({
    SegregationGuideQuery query = const SegregationGuideQuery(),
  });

  Future<SegregationGuideItem?> fetchByCategory(SegregationCategory category);
}

/// Local dataset-backed implementation of [SegregationGuideService].
class LocalSegregationGuideService implements SegregationGuideService {
  const LocalSegregationGuideService({
    this.seedItems,
  });

  final List<SegregationGuideItem>? seedItems;

  @override
  Future<List<SegregationGuideItem>> fetchGuides({
    SegregationGuideQuery query = const SegregationGuideQuery(),
  }) async {
    final source = seedItems ?? SegregationGuideData.items;
    final searchTerm = query.normalizedSearch;

    final filtered = source.where((item) {
      if (query.category != null && item.category != query.category) {
        return false;
      }

      if (searchTerm.isNotEmpty && !_matchesSearch(item, searchTerm)) {
        return false;
      }

      return true;
    }).toList();

    return List<SegregationGuideItem>.unmodifiable(filtered);
  }

  @override
  Future<SegregationGuideItem?> fetchByCategory(
    SegregationCategory category,
  ) async {
    final source = seedItems ?? SegregationGuideData.items;
    for (final item in source) {
      if (item.category == category) {
        return item;
      }
    }
    return null;
  }

  static bool _matchesSearch(SegregationGuideItem item, String term) {
    if (item.category.label.toLowerCase().contains(term)) return true;
    if (item.category.binLabel.toLowerCase().contains(term)) return true;
    if (item.tagline.toLowerCase().contains(term)) return true;
    if (item.disposalMethod.toLowerCase().contains(term)) return true;
    if (item.recyclingPossibilities.toLowerCase().contains(term)) return true;

    final composting = item.compostingGuidance?.toLowerCase() ?? '';
    if (composting.contains(term)) return true;

    if (item.examples.any((e) => e.toLowerCase().contains(term))) return true;
    if (item.disposalSteps.any((s) => s.toLowerCase().contains(term))) {
      return true;
    }
    if (item.safetyPrecautions.any((p) => p.toLowerCase().contains(term))) {
      return true;
    }

    return false;
  }
}
