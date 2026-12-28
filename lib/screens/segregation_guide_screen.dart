import 'package:flutter/material.dart';

import '../models/segregation_guide.dart';
import '../services/segregation_guide_service.dart';
import '../theme/app_theme.dart';
import '../widgets/reports/report_search_bar.dart';
import '../widgets/reports/report_state_views.dart';
import '../widgets/segregation/segregation_category_card.dart';
import '../widgets/segregation/segregation_filter_bar.dart';
import 'segregation_detail_screen.dart';

/// Browseable waste segregation & recycling guidance screen with search and
/// category filtering.
class SegregationGuideScreen extends StatefulWidget {
  const SegregationGuideScreen({
    super.key,
    this.guideService = const LocalSegregationGuideService(),
  });

  final SegregationGuideService guideService;

  @override
  State<SegregationGuideScreen> createState() => _SegregationGuideScreenState();
}

class _SegregationGuideScreenState extends State<SegregationGuideScreen> {
  final TextEditingController _searchController = TextEditingController();

  SegregationGuideQuery _query = const SegregationGuideQuery();
  List<SegregationGuideItem> _items = const [];
  bool _isLoading = true;
  String? _errorMessage;
  int _requestSequence = 0;

  @override
  void initState() {
    super.initState();
    _loadGuides();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadGuides() async {
    final requestId = ++_requestSequence;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final fetched = await widget.guideService.fetchGuides(query: _query);
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _items = fetched;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (_) {
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Unable to load segregation guides right now.';
      });
    }
  }

  void _applyQuery(SegregationGuideQuery nextQuery) {
    setState(() {
      _query = nextQuery;
    });
    _loadGuides();
  }

  void _onSearchChanged(String value) {
    _applyQuery(_query.copyWith(searchQuery: value));
  }

  void _clearSearch() {
    _searchController.clear();
    _applyQuery(_query.copyWith(searchQuery: ''));
  }

  void _selectCategory(SegregationCategory? category) {
    _applyQuery(
      category == null
          ? _query.copyWith(clearCategory: true)
          : _query.copyWith(category: category),
    );
  }

  void _clearAllFilters() {
    _searchController.clear();
    _applyQuery(_query.cleared());
  }

  void _openDetails(SegregationGuideItem item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SegregationDetailScreen(item: item),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: AppColors.scaffoldBackground,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textPrimary,
                size: 20,
              ),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Segregation & Recycling',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              _isLoading
                  ? 'Loading categories...'
                  : '${_items.length} waste ${_items.length == 1 ? 'category' : 'categories'}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.subtleDivider),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth >= 600 ? 28.0 : 20.0;

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        16,
                        horizontalPadding,
                        12,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ReportSearchBar(
                            controller: _searchController,
                            hintText:
                                'Search waste items, categories, or tips...',
                            onChanged: _onSearchChanged,
                            onClear: _clearSearch,
                          ),
                          const SizedBox(height: 12),
                          SegregationFilterBar(
                            query: _query,
                            onCategorySelected: _selectCategory,
                            onClearFilters: _clearAllFilters,
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _buildBody(horizontalPadding, constraints.maxWidth),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBody(double horizontalPadding, double availableWidth) {
    if (_isLoading) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: const ReportStatusStateCard(
          icon: Icons.recycling_rounded,
          title: 'Loading Segregation Guide',
          message: 'Preparing waste sorting and recycling instructions...',
          isLoading: true,
        ),
      );
    }

    if (_errorMessage != null) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: ReportStatusStateCard(
          icon: Icons.error_outline_rounded,
          title: 'Unable to Load Guide',
          message: _errorMessage!,
          isError: true,
          actionLabel: 'Retry',
          onAction: _loadGuides,
        ),
      );
    }

    if (_items.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: ReportStatusStateCard(
          icon: Icons.search_off_rounded,
          title: 'No Matching Categories',
          message: 'Try another waste keyword or reset your category filter.',
          actionLabel: _query.hasActiveFilters ? 'Clear Filters' : null,
          onAction: _query.hasActiveFilters ? _clearAllFilters : null,
        ),
      );
    }

    if (availableWidth >= 720) {
      final crossAxisCount = availableWidth >= 1020 ? 3 : 2;
      final rowCount = (_items.length / crossAxisCount).ceil();
      return ListView.builder(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          4,
          horizontalPadding,
          28,
        ),
        itemCount: rowCount,
        itemBuilder: (context, rowIndex) {
          final start = rowIndex * crossAxisCount;
          final isLastRow = rowIndex == rowCount - 1;
          return Padding(
            padding: EdgeInsets.only(bottom: isLastRow ? 0 : 14),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < crossAxisCount; col++) ...[
                    if (col > 0) const SizedBox(width: 14),
                    Expanded(
                      child: start + col < _items.length
                          ? SegregationCategoryCard(
                              item: _items[start + col],
                              onTap: () => _openDetails(_items[start + col]),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      );
    }

    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        4,
        horizontalPadding,
        28,
      ),
      itemCount: _items.length,
      itemBuilder: (context, index) {
        final item = _items[index];
        final isLast = index == _items.length - 1;
        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
          child: SegregationCategoryCard(
            item: item,
            onTap: () => _openDetails(item),
          ),
        );
      },
    );
  }
}
