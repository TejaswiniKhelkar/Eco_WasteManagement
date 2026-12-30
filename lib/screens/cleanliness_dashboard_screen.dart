import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/auth_models.dart';
import '../models/cleanliness_dashboard_models.dart';
import '../models/ward_analytics_models.dart';
import '../models/waste_report.dart';
import '../services/location_service.dart';
import '../services/supabase_ward_analytics_service.dart';
import '../services/ward_analytics_service.dart';
import '../services/ward_trends_service.dart';
import '../services/waste_report_service.dart';
import '../services/local_ward_analytics_service.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/cleanliness_indicator_card.dart';
import '../widgets/dashboard/dashboard_kpi_grid.dart';
import '../widgets/dashboard/incident_trend_chart_card.dart';
import '../widgets/dashboard/ward_comparison_list_card.dart';
import '../widgets/design_system/design_system.dart';
import 'map_screen.dart';

/// Municipal Cleanliness Intelligence Dashboard backed by canonical ward
/// incident aggregations and verified resolution records.
///
/// Strictly enforces role-based access: citizen accounts and unlinked/inactive
/// staff sessions are blocked with an explicit Access Denied state.
class CleanlinessDashboardScreen extends StatefulWidget {
  const CleanlinessDashboardScreen({
    super.key,
    required this.session,
    this.analyticsService,
    this.trendsService,
    this.reportService,
    this.locationService = const GeolocatorLocationService(),
    this.mapTileProvider,
  });

  final AuthUserSession session;
  final WardAnalyticsService? analyticsService;
  final WardTrendsService? trendsService;
  final WasteReportService? reportService;
  final LocationService locationService;
  final TileProvider? mapTileProvider;

  @override
  State<CleanlinessDashboardScreen> createState() =>
      _CleanlinessDashboardScreenState();
}

class _CleanlinessDashboardScreenState
    extends State<CleanlinessDashboardScreen> {
  late final WasteReportService _reportService;
  late final WardAnalyticsService _analyticsService;
  late final WardTrendsService _trendsService;

  bool _isLoadingAnalytics = true;
  bool _isLoadingTrends = true;
  String? _analyticsError;
  WardAnalyticsFailureKind? _analyticsErrorKind;
  String? _trendsError;

  WardAnalyticsResult? _analyticsResult;
  List<WardAggregationSummary> _knownWards = const [];
  List<CleanlinessTrendPoint> _trendPoints = const [];

  String? _selectedWardId;
  DashboardDatePreset _datePreset = DashboardDatePreset.last30Days;
  DateTimeRange? _customRange;
  WasteReportStatus? _selectedStatus;
  TrendGranularity _trendGranularity = TrendGranularity.daily;
  WardSortField _sortField = WardSortField.incidentCount;
  bool _sortDescending = true;

  int _requestSequence = 0;

  bool get _isAuthorizedForDashboard {
    if (widget.session.resolveAuthorizationError() != null) {
      return false;
    }
    final role = widget.session.primaryRole;
    return role == AppUserRole.municipalAuthority ||
        role == AppUserRole.collectionTeam ||
        role == AppUserRole.admin;
  }

  @override
  void initState() {
    super.initState();
    _reportService = widget.reportService ?? SampleWasteReportService();
    final useSupabase =
        SupabaseConfig.isConfigured && widget.reportService == null;
    _analyticsService = widget.analyticsService ??
        (useSupabase
            ? SupabaseWardAnalyticsService(client: Supabase.instance.client)
            : LocalWardAnalyticsService(reportService: _reportService));
    _trendsService = widget.trendsService ??
        (useSupabase
            ? SupabaseWardTrendsService(client: Supabase.instance.client)
            : LocalWardTrendsService(reportService: _reportService));

    if (_isAuthorizedForDashboard) {
      _loadDashboard();
    } else {
      _isLoadingAnalytics = false;
      _isLoadingTrends = false;
    }
  }

  ({DateTime? since, DateTime? until}) _resolveWindow() {
    final custom = _customRange;
    if (custom != null) {
      return (
        since: DateTime(custom.start.year, custom.start.month, custom.start.day),
        until: DateTime(
          custom.end.year,
          custom.end.month,
          custom.end.day,
          23,
          59,
          59,
        ),
      );
    }
    final now = DateTime.now();
    return (
      since: _datePreset.resolveSince(now),
      until: _datePreset == DashboardDatePreset.allHistory ? null : now,
    );
  }

  Future<void> _loadDashboard() async {
    if (!_isAuthorizedForDashboard) return;
    final requestId = ++_requestSequence;

    setState(() {
      _isLoadingAnalytics = true;
      _isLoadingTrends = true;
      _analyticsError = null;
      _analyticsErrorKind = null;
      _trendsError = null;
    });

    final window = _resolveWindow();
    final canQueryUnassigned = _selectedWardId == null &&
        (widget.session.isSuperAdmin || widget.session.isMunicipalAuthority);

    final analyticsFuture = _analyticsService.fetchWardAnalytics(
      WardAnalyticsQuery(
        wardId: _selectedWardId,
        since: window.since,
        until: window.until,
        includeUnassignedSummary: canQueryUnassigned,
      ),
    );
    final trendsFuture = _loadTrendsFuture(window);

    try {
      final result = await analyticsFuture;
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _analyticsResult = result;
        if (_selectedWardId == null) {
          _knownWards = result.wards;
        } else if (_knownWards.isEmpty && result.wards.isNotEmpty) {
          _knownWards = result.wards;
        }
        _isLoadingAnalytics = false;
      });
    } on WardAnalyticsException catch (err) {
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _analyticsError = err.message;
        _analyticsErrorKind = err.kind;
        _isLoadingAnalytics = false;
      });
    } catch (_) {
      if (!mounted || requestId != _requestSequence) return;
      setState(() {
        _analyticsError =
            'Unable to load ward cleanliness intelligence right now.';
        _analyticsErrorKind = WardAnalyticsFailureKind.serverError;
        _isLoadingAnalytics = false;
      });
    }

    await trendsFuture(requestId);
  }

  Future<void> Function(int requestId) _loadTrendsFuture(
    ({DateTime? since, DateTime? until}) window,
  ) {
    final future = _trendsService.fetchTrends(
      wardId: _selectedWardId,
      granularity: _trendGranularity,
      statusFilter: _selectedStatus,
      since: window.since,
      until: window.until,
    );

    return (int requestId) async {
      try {
        final points = await future;
        if (!mounted || requestId != _requestSequence) return;
        setState(() {
          _trendPoints = points;
          _trendsError = null;
          _isLoadingTrends = false;
        });
      } on WardAnalyticsException catch (err) {
        if (!mounted || requestId != _requestSequence) return;
        setState(() {
          _trendsError = err.message;
          _isLoadingTrends = false;
        });
      } catch (_) {
        if (!mounted || requestId != _requestSequence) return;
        setState(() {
          _trendsError = 'Unable to load trend data right now.';
          _isLoadingTrends = false;
        });
      }
    };
  }

  Future<void> _reloadTrendsOnly() async {
    if (!_isAuthorizedForDashboard) return;
    final requestId = ++_requestSequence;
    setState(() {
      _isLoadingTrends = true;
      _trendsError = null;
    });
    final window = _resolveWindow();
    await _loadTrendsFuture(window)(requestId);
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 14)),
            end: now,
          ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customRange = picked;
    });
    await _loadDashboard();
  }

  void _resetFilters() {
    setState(() {
      _selectedWardId = null;
      _selectedStatus = null;
      _customRange = null;
      _datePreset = DashboardDatePreset.last30Days;
      _trendGranularity = TrendGranularity.daily;
    });
    _loadDashboard();
  }

  void _openWasteMap([WardAggregationSummary? ward]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text(
              ward == null ? 'Waste Incident Map' : '${ward.wardName} Map',
            ),
          ),
          body: Column(
            children: [
              if (ward != null)
                Container(
                  width: double.infinity,
                  color: AppColors.mintSurface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.explore_outlined,
                        size: 16,
                        color: AppColors.deepForest,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${ward.wardName} • ${ward.activeIncidents} active / ${ward.totalIncidents} canonical incidents',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.deepForest,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: MapScreen(
                  isActive: true,
                  locationService: widget.locationService,
                  reportService: _reportService,
                  tileProvider: widget.mapTileProvider,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Cleanliness Intelligence'),
        actions: _isAuthorizedForDashboard
            ? [
                IconButton(
                  key: const ValueKey('dashboard_map_nav_button'),
                  tooltip: 'Open Waste Map',
                  onPressed: () => _openWasteMap(),
                  icon: const Icon(Icons.map_outlined),
                ),
                IconButton(
                  key: const ValueKey('dashboard_refresh_button'),
                  tooltip: 'Refresh Analytics',
                  onPressed: _isLoadingAnalytics ? null : _loadDashboard,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ]
            : null,
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: SafeArea(
          child: !_isAuthorizedForDashboard
              ? _UnauthorizedDashboardView(
                  onBack: () => Navigator.of(context).maybePop(),
                )
              : _buildAuthorizedBody(context),
        ),
      ),
    );
  }

  Widget _buildAuthorizedBody(BuildContext context) {
    if (_isLoadingAnalytics && _analyticsResult == null) {
      return const Center(
        key: ValueKey('dashboard_loading_state'),
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: AppSpacing.md),
              Text(
                'Loading ward cleanliness intelligence...',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_analyticsError != null) {
      if (_analyticsErrorKind == WardAnalyticsFailureKind.unauthorized) {
        return _UnauthorizedDashboardView(
          message: _analyticsError,
          onBack: () => Navigator.of(context).maybePop(),
        );
      }
      return _ErrorDashboardView(
        message: _analyticsError!,
        isNotDeployed:
            _analyticsErrorKind == WardAnalyticsFailureKind.rpcNotDeployed,
        onRetry: _loadDashboard,
      );
    }

    final result = _analyticsResult;
    if (result == null) {
      return _EmptyDashboardView(
        onResetFilters: _resetFilters,
        onOpenMap: () => _openWasteMap(),
      );
    }

    final wardOptions = _knownWards.isNotEmpty ? _knownWards : result.wards;
    final indicators = CleanlinessIndicatorCalculator.sortIndicators(
      result.wards.map(CleanlinessIndicatorCalculator.evaluateWard),
      sortBy: _sortField,
      descending: _sortDescending,
    );
    final overall = CleanlinessIndicatorCalculator.evaluateOverall(
      wards: result.wards,
      unassignedSummary: result.unassignedSummary,
    );

    String? selectedWardLabel;
    if (_selectedWardId != null) {
      for (final w in wardOptions) {
        if (w.wardId == _selectedWardId) {
          selectedWardLabel = w.wardName;
          break;
        }
      }
    }

    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          final horizontalPadding = isWide ? AppSpacing.xl : AppSpacing.md;

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              AppSpacing.md,
              horizontalPadding,
              AppSpacing.xxl,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RoleScopeHeader(
                      session: widget.session,
                      isSupabaseBacked: result.isSupabaseBacked,
                      onOpenMap: () => _openWasteMap(),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _DashboardFilterCard(
                      wards: wardOptions,
                      selectedWardId: _selectedWardId,
                      onWardChanged: (wardId) {
                        setState(() => _selectedWardId = wardId);
                        _loadDashboard();
                      },
                      datePreset: _datePreset,
                      customRange: _customRange,
                      onPresetChanged: (preset) {
                        setState(() {
                          _customRange = null;
                          _datePreset = preset;
                        });
                        _loadDashboard();
                      },
                      onPickCustomRange: _pickCustomDateRange,
                      onClearCustomRange: () {
                        setState(() => _customRange = null);
                        _loadDashboard();
                      },
                      selectedStatus: _selectedStatus,
                      onStatusChanged: (status) {
                        setState(() => _selectedStatus = status);
                        _reloadTrendsOnly();
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (result.isEmpty)
                      _EmptyDashboardView(
                        compact: true,
                        onResetFilters: _resetFilters,
                        onOpenMap: () => _openWasteMap(),
                      )
                    else if (isWide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                CleanlinessIndicatorCard(
                                  summary: overall,
                                  selectedWardLabel: selectedWardLabel,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                IncidentTrendChartCard(
                                  granularity: _trendGranularity,
                                  points: _trendPoints,
                                  isLoading: _isLoadingTrends,
                                  errorMessage: _trendsError,
                                  onRetry: _reloadTrendsOnly,
                                  onGranularityChanged: (g) {
                                    setState(() => _trendGranularity = g);
                                    _reloadTrendsOnly();
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                DashboardKpiGrid(
                                  summary: overall,
                                  selectedStatus: _selectedStatus,
                                  onStatusSelected: (status) {
                                    setState(() => _selectedStatus = status);
                                    _reloadTrendsOnly();
                                  },
                                ),
                                const SizedBox(height: AppSpacing.md),
                                WardComparisonListCard(
                                  wards: indicators,
                                  sortField: _sortField,
                                  sortDescending: _sortDescending,
                                  selectedWardId: _selectedWardId,
                                  onSortFieldChanged: (f) =>
                                      setState(() => _sortField = f),
                                  onToggleSortDirection: () => setState(
                                    () => _sortDescending = !_sortDescending,
                                  ),
                                  onSelectWard: (wardId) {
                                    setState(() => _selectedWardId = wardId);
                                    _loadDashboard();
                                  },
                                  onExploreWardOnMap: _openWasteMap,
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    else ...[
                      CleanlinessIndicatorCard(
                        summary: overall,
                        selectedWardLabel: selectedWardLabel,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      DashboardKpiGrid(
                        summary: overall,
                        selectedStatus: _selectedStatus,
                        onStatusSelected: (status) {
                          setState(() => _selectedStatus = status);
                          _reloadTrendsOnly();
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      IncidentTrendChartCard(
                        granularity: _trendGranularity,
                        points: _trendPoints,
                        isLoading: _isLoadingTrends,
                        errorMessage: _trendsError,
                        onRetry: _reloadTrendsOnly,
                        onGranularityChanged: (g) {
                          setState(() => _trendGranularity = g);
                          _reloadTrendsOnly();
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                      WardComparisonListCard(
                        wards: indicators,
                        sortField: _sortField,
                        sortDescending: _sortDescending,
                        selectedWardId: _selectedWardId,
                        onSortFieldChanged: (f) =>
                            setState(() => _sortField = f),
                        onToggleSortDirection: () => setState(
                          () => _sortDescending = !_sortDescending,
                        ),
                        onSelectWard: (wardId) {
                          setState(() => _selectedWardId = wardId);
                          _loadDashboard();
                        },
                        onExploreWardOnMap: _openWasteMap,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RoleScopeHeader extends StatelessWidget {
  const _RoleScopeHeader({
    required this.session,
    required this.isSupabaseBacked,
    required this.onOpenMap,
  });

  final AuthUserSession session;
  final bool isSupabaseBacked;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    final role = session.primaryRole ?? AppUserRole.citizen;
    final scopeSummary = switch (role) {
      AppUserRole.admin => 'Platform-wide Ward Analytics',
      AppUserRole.municipalAuthority =>
        session.activeAuthorities.isNotEmpty
            ? 'Jurisdiction: ${session.activeAuthorities.map((a) => a.authorityName ?? a.authorityId).join(', ')}'
            : 'Authorized Municipal Jurisdiction',
      AppUserRole.collectionTeam =>
        session.activeTeams.isNotEmpty
            ? 'Team Scope: ${session.activeTeams.map((t) => t.teamName ?? t.teamId).join(', ')}'
            : 'Assigned Collection Team Wards',
      AppUserRole.citizen => 'Restricted',
    };

    return EcoLayeredCard(
      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
      borderRadius: AppRadii.lg,
      showBottomBevel: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 460;
          final meta = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.softMint,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                    child: Text(
                      role.label,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.deepForest,
                      ),
                    ),
                  ),
                  Text(
                    isSupabaseBacked
                        ? 'Supabase PostGIS RLS'
                        : 'Local Demonstration Data',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                scopeSummary,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          );

          final mapBtn = OutlinedButton.icon(
            key: const ValueKey('header_explore_map_button'),
            onPressed: onOpenMap,
            icon: const Icon(Icons.layers_outlined, size: 17),
            label: const Text('Explore Heatmap & Map'),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                meta,
                const SizedBox(height: AppSpacing.sm),
                mapBtn,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: meta),
              const SizedBox(width: AppSpacing.sm),
              mapBtn,
            ],
          );
        },
      ),
    );
  }
}

class _DashboardFilterCard extends StatelessWidget {
  const _DashboardFilterCard({
    required this.wards,
    required this.selectedWardId,
    required this.onWardChanged,
    required this.datePreset,
    required this.customRange,
    required this.onPresetChanged,
    required this.onPickCustomRange,
    required this.onClearCustomRange,
    required this.selectedStatus,
    required this.onStatusChanged,
  });

  final List<WardAggregationSummary> wards;
  final String? selectedWardId;
  final ValueChanged<String?> onWardChanged;
  final DashboardDatePreset datePreset;
  final DateTimeRange? customRange;
  final ValueChanged<DashboardDatePreset> onPresetChanged;
  final VoidCallback onPickCustomRange;
  final VoidCallback onClearCustomRange;
  final WasteReportStatus? selectedStatus;
  final ValueChanged<WasteReportStatus?> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    final effectiveSelectedWard =
        wards.any((w) => w.wardId == selectedWardId) ? selectedWardId : null;

    return EcoLayeredCard(
      key: const ValueKey('dashboard_filters_card'),
      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
      borderRadius: AppRadii.lg,
      showBottomBevel: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 190, maxWidth: 280),
                child: DropdownButtonFormField<String?>(
                  key: const ValueKey('dashboard_ward_dropdown'),
                  initialValue: effectiveSelectedWard,
                  isExpanded: true,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Ward Scope',
                    filled: true,
                    fillColor: AppColors.mintGlow,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                      borderSide: const BorderSide(
                        color: AppColors.softMintBorder,
                      ),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All Authorized Wards'),
                    ),
                    for (final ward in wards)
                      DropdownMenuItem<String?>(
                        value: ward.wardId,
                        child: Text(
                          ward.wardName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: onWardChanged,
                ),
              ),
              for (final preset in DashboardDatePreset.values)
                ChoiceChip(
                  key: ValueKey('date_preset_${preset.shortLabel}'),
                  label: Text(preset.shortLabel),
                  selected: customRange == null && datePreset == preset,
                  onSelected: (_) => onPresetChanged(preset),
                ),
              ActionChip(
                key: const ValueKey('custom_date_range_chip'),
                avatar: const Icon(Icons.date_range_outlined, size: 16),
                label: Text(
                  customRange == null
                      ? 'Custom Dates'
                      : '${customRange!.start.day}/${customRange!.start.month} - ${customRange!.end.day}/${customRange!.end.month}',
                ),
                onPressed: onPickCustomRange,
              ),
              if (customRange != null)
                IconButton(
                  tooltip: 'Clear custom dates',
                  onPressed: onClearCustomRange,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Status:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
              FilterChip(
                key: const ValueKey('status_filter_all'),
                label: const Text('All'),
                selected: selectedStatus == null,
                onSelected: (_) => onStatusChanged(null),
              ),
              for (final status in WasteReportStatus.values)
                FilterChip(
                  key: ValueKey('status_filter_${status.apiKey}'),
                  label: Text(status.label),
                  selected: selectedStatus == status,
                  onSelected: (_) => onStatusChanged(
                    selectedStatus == status ? null : status,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UnauthorizedDashboardView extends StatelessWidget {
  const _UnauthorizedDashboardView({
    required this.onBack,
    this.message,
  });

  final VoidCallback onBack;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey('dashboard_unauthorized_view'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: EcoLayeredCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: const BoxDecoration(
                    color: AppColors.alertCoralBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_outline_rounded,
                    size: 30,
                    color: AppColors.alertCoral,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Access Denied',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  message ??
                      'Cleanliness Intelligence analytics are restricted to authorized Municipal Authorities, Collection Teams, and Admins.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton(
                  onPressed: onBack,
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorDashboardView extends StatelessWidget {
  const _ErrorDashboardView({
    required this.message,
    required this.isNotDeployed,
    required this.onRetry,
  });

  final String message;
  final bool isNotDeployed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey('dashboard_error_view'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: EcoLayeredCard(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isNotDeployed
                      ? Icons.cloud_off_rounded
                      : Icons.error_outline_rounded,
                  size: 38,
                  color: isNotDeployed
                      ? AppColors.warningAmber
                      : AppColors.alertCoral,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  isNotDeployed
                      ? 'Backend RPC Pending Deployment'
                      : 'Unable to Load Analytics',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyDashboardView extends StatelessWidget {
  const _EmptyDashboardView({
    required this.onResetFilters,
    required this.onOpenMap,
    this.compact = false,
  });

  final VoidCallback onResetFilters;
  final VoidCallback onOpenMap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final card = EcoLayeredCard(
      key: const ValueKey('dashboard_empty_view'),
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.eco_outlined,
            size: 38,
            color: AppColors.primaryGreen,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No Ward Incident Data',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          const Text(
            'No canonical waste incidents match the active ward or date range filters.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton(
                onPressed: onResetFilters,
                child: const Text('Reset Filters'),
              ),
              FilledButton.icon(
                onPressed: onOpenMap,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('Open Waste Map'),
              ),
            ],
          ),
        ],
      ),
    );

    if (compact) return card;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: card,
        ),
      ),
    );
  }
}
