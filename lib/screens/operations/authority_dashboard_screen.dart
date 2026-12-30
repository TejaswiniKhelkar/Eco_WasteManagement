import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../models/auth_models.dart';
import '../../models/incident_operations_models.dart';
import '../../models/notification_models.dart';
import '../../models/waste_report.dart';
import '../../services/camera_service.dart';
import '../../services/image_compression_service.dart';
import '../../services/incident_operations_service.dart';
import '../../services/location_service.dart';
import '../../services/local_incident_operations_service.dart';
import '../../services/notification_service.dart';
import '../../services/waste_report_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design_system/design_system.dart';
import '../../widgets/notifications/notification_bell_button.dart';
import '../../widgets/operations/incident_operations_card.dart';
import '../map_screen.dart';
import '../notifications/notification_center_screen.dart';
import 'incident_operations_detail_screen.dart';

/// Jurisdiction-scoped Municipal Authority Operations Dashboard for managing
/// complaints, team dispatch, duplicate incident counts, and proof verification.
class AuthorityDashboardScreen extends StatefulWidget {
  const AuthorityDashboardScreen({
    super.key,
    required this.session,
    this.operationsService,
    this.notificationService,
    this.cameraService = const ImagePickerCameraService(),
    this.compressionService = const FlutterImageCompressionService(),
    this.locationService = const GeolocatorLocationService(),
    this.reportService,
    this.mapTileProvider,
  });

  final AuthUserSession session;
  final IncidentOperationsService? operationsService;
  final NotificationService? notificationService;
  final CameraService cameraService;
  final ImageCompressionService compressionService;
  final LocationService locationService;
  final WasteReportService? reportService;
  final TileProvider? mapTileProvider;

  @override
  State<AuthorityDashboardScreen> createState() =>
      _AuthorityDashboardScreenState();
}

class _AuthorityDashboardScreenState extends State<AuthorityDashboardScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final IncidentOperationsService _operationsService;
  StreamSubscription<IncidentRealtimeEvent>? _realtimeSub;

  bool _isLoading = true;
  String? _errorMessage;
  bool _isUnauthorized = false;

  List<OperationalIncident> _allAuthorizedIncidents = const [];
  List<OperationalIncident> _filteredIncidents = const [];

  String? _selectedWardKey;
  WasteReportStatus? _selectedStatus;
  bool _onlyUnassigned = false;

  bool get _isAuthorized {
    if (widget.session.resolveAuthorizationError() != null) return false;
    return widget.session.isSuperAdmin || widget.session.isMunicipalAuthority;
  }

  @override
  void initState() {
    super.initState();
    _operationsService = widget.operationsService ??
        LocalIncidentOperationsService(
          reportService: widget.reportService ?? SampleWasteReportService(),
        );
    _operationsService.changes.addListener(_onServiceChanged);

    if (_isAuthorized) {
      _realtimeSub = widget.notificationService?.incidentUpdates.listen((_) {
        if (mounted) _loadIncidents();
      });
      _loadIncidents();
    } else {
      _isLoading = false;
      _isUnauthorized = true;
      _errorMessage =
          'Authority operations are restricted to active Municipal Authorities and Administrators.';
    }
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _operationsService.changes.removeListener(_onServiceChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onServiceChanged() {
    if (mounted && _isAuthorized) {
      _loadIncidents();
    }
  }

  Future<void> _loadIncidents() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isUnauthorized = false;
    });

    try {
      final all = await _operationsService.fetchAuthorityIncidents(
        session: widget.session,
      );
      if (!mounted) return;
      setState(() {
        _allAuthorizedIncidents = all;
        _filteredIncidents = _applyClientFilters(all);
        _isLoading = false;
      });
    } on IncidentOperationsException catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.message;
        _isUnauthorized = err.kind == OperationsFailureKind.unauthorized;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load municipal authority operations.';
        _isLoading = false;
      });
    }
  }

  List<OperationalIncident> _applyClientFilters(
    List<OperationalIncident> source,
  ) {
    final q = _searchController.text.trim().toLowerCase();
    return source.where((inc) {
      if (_selectedWardKey != null) {
        final key = inc.wardId ?? '__unassigned__';
        if (key != _selectedWardKey) return false;
      }
      if (_selectedStatus != null && inc.status != _selectedStatus) {
        return false;
      }
      if (_onlyUnassigned && inc.hasAssignedTeam) return false;
      if (q.isNotEmpty) {
        final hay = [
          inc.incidentId,
          inc.addressText ?? '',
          inc.wardName ?? '',
          inc.category.label,
          inc.description,
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList(growable: false);
  }

  void _refreshFilteredView() {
    setState(() {
      _filteredIncidents = _applyClientFilters(_allAuthorizedIncidents);
    });
  }

  void _openIncidentDetail(OperationalIncident incident) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => IncidentOperationsDetailScreen(
          incidentId: incident.incidentId,
          session: widget.session,
          operationsService: _operationsService,
          notificationService: widget.notificationService,
          cameraService: widget.cameraService,
          compressionService: widget.compressionService,
          locationService: widget.locationService,
          reportService: widget.reportService,
          mapTileProvider: widget.mapTileProvider,
        ),
      ),
    );
  }

  void _openMap([OperationalIncident? incident]) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text(
              incident == null
                  ? 'Jurisdiction Waste Map'
                  : '${incident.category.label} Incident',
            ),
          ),
          body: MapScreen(
            isActive: true,
            focusedReport: incident?.toFocusedMapReport(),
            locationService: widget.locationService,
            reportService: widget.reportService,
            tileProvider: widget.mapTileProvider,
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
        title: const Text('Authority Operations'),
        actions: _isAuthorized
            ? [
                if (widget.notificationService != null)
                  NotificationBellButton(
                    notificationService: widget.notificationService!,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => NotificationCenterScreen(
                            session: widget.session,
                            notificationService: widget.notificationService!,
                            operationsService: _operationsService,
                            reportService: widget.reportService,
                            locationService: widget.locationService,
                            mapTileProvider: widget.mapTileProvider,
                          ),
                        ),
                      );
                    },
                  ),
                IconButton(
                  tooltip: 'Open Waste Map',
                  onPressed: () => _openMap(),
                  icon: const Icon(Icons.map_outlined),
                ),
                IconButton(
                  key: const ValueKey('authority_refresh_button'),
                  tooltip: 'Refresh Operations',
                  onPressed: _isLoading ? null : _loadIncidents,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ]
            : null,
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: SafeArea(
          child: _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading && _allAuthorizedIncidents.isEmpty) {
      return const Center(
        key: ValueKey('authority_ops_loading'),
        child: CircularProgressIndicator(),
      );
    }

    if (_isUnauthorized || _errorMessage != null) {
      return Center(
        key: ValueKey(
          _isUnauthorized ? 'authority_ops_unauthorized' : 'authority_ops_error',
        ),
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
                    _isUnauthorized
                        ? Icons.lock_outline_rounded
                        : Icons.error_outline_rounded,
                    size: 38,
                    color: AppColors.alertCoral,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _isUnauthorized ? 'Access Denied' : 'Operations Error',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _errorMessage ?? 'Access restricted.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (!_isUnauthorized)
                    FilledButton.icon(
                      onPressed: _loadIncidents,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Go Back'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final summary =
        AuthorityOperationsSummary.fromIncidents(_allAuthorizedIncidents);

    return RefreshIndicator(
      onRefresh: _loadIncidents,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 900;
          final pad = isWide ? AppSpacing.xl : AppSpacing.md;

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pad),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1140),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _AuthorityKpiRow(summary: summary),
                    if (summary.pendingVerificationCount > 0) ...[
                      const SizedBox(height: AppSpacing.sm),
                      EcoLayeredCard(
                        key: const ValueKey('pending_verification_notice'),
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        borderRadius: AppRadii.md,
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                        ),
                        showBottomBevel: false,
                        child: Row(
                          children: [
                            const Icon(
                              Icons.fact_check_outlined,
                              color: AppColors.warningAmber,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                '${summary.pendingVerificationCount} ${summary.pendingVerificationCount == 1 ? 'incident has' : 'incidents have'} submitted cleanup proof awaiting verification.',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (summary.wardOverviews.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      _WardOverviewStrip(
                        wards: summary.wardOverviews,
                        selectedWardKey: _selectedWardKey,
                        onSelectWard: (key) {
                          _selectedWardKey =
                              _selectedWardKey == key ? null : key;
                          _refreshFilteredView();
                        },
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    _AuthorityFilterBar(
                      searchController: _searchController,
                      selectedStatus: _selectedStatus,
                      onlyUnassigned: _onlyUnassigned,
                      onSearchChanged: (_) => _refreshFilteredView(),
                      onStatusChanged: (status) {
                        _selectedStatus = status;
                        _refreshFilteredView();
                      },
                      onToggleUnassigned: (val) {
                        _onlyUnassigned = val;
                        _refreshFilteredView();
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (_filteredIncidents.isEmpty)
                      EcoLayeredCard(
                        key: const ValueKey('authority_ops_empty'),
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.inbox_outlined,
                              size: 36,
                              color: AppColors.textMuted,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            const Text(
                              'No Authorized Incidents Match',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Adjust filters or refresh to inspect complaints in your jurisdiction.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textSecondary),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            OutlinedButton(
                              onPressed: () {
                                _searchController.clear();
                                _selectedWardKey = null;
                                _selectedStatus = null;
                                _onlyUnassigned = false;
                                _refreshFilteredView();
                              },
                              child: const Text('Clear Filters'),
                            ),
                          ],
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _filteredIncidents.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final inc = _filteredIncidents[index];
                          return IncidentOperationsCard(
                            incident: inc,
                            actionLabel: 'Inspect & Assign',
                            onTap: () => _openIncidentDetail(inc),
                            onOpenMap: () => _openMap(inc),
                          );
                        },
                      ),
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

class _AuthorityKpiRow extends StatelessWidget {
  const _AuthorityKpiRow({required this.summary});

  final AuthorityOperationsSummary summary;

  @override
  Widget build(BuildContext context) {
    final items = [
      ('Total', '${summary.totalIncidents}', AppColors.deepForest),
      ('Submitted', '${summary.submittedCount}', AppColors.warningAmber),
      ('Under Review', '${summary.underReviewCount}', const Color(0xFF0284C7)),
      ('In Progress', '${summary.inProgressCount}', AppColors.infoTeal),
      ('Verified', '${summary.verifiedResolvedCount}', AppColors.primaryGreen),
      ('Unassigned', '${summary.unassignedCount}', AppColors.alertCoral),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 780 ? 6 : (constraints.maxWidth >= 460 ? 3 : 2);
        const gap = AppSpacing.xs;
        final w = (constraints.maxWidth - (gap * (cols - 1))) / cols;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final item in items)
              SizedBox(
                width: w,
                child: EcoLayeredCard(
                  padding: const EdgeInsets.all(12),
                  borderRadius: AppRadii.md,
                  showBottomBevel: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: item.$3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WardOverviewStrip extends StatelessWidget {
  const _WardOverviewStrip({
    required this.wards,
    required this.selectedWardKey,
    required this.onSelectWard,
  });

  final List<AuthorityWardOverview> wards;
  final String? selectedWardKey;
  final ValueChanged<String> onSelectWard;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
      borderRadius: AppRadii.lg,
      showBottomBevel: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ward-wise Incident Overview',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.deepForest,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final w in wards)
                ChoiceChip(
                  key: ValueKey('authority_ward_chip_${w.wardKey}'),
                  label: Text(
                    '${w.wardName}: ${w.activeIncidents}/${w.totalIncidents} active',
                  ),
                  selected: selectedWardKey == w.wardKey,
                  onSelected: (_) => onSelectWard(w.wardKey),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AuthorityFilterBar extends StatelessWidget {
  const _AuthorityFilterBar({
    required this.searchController,
    required this.selectedStatus,
    required this.onlyUnassigned,
    required this.onSearchChanged,
    required this.onStatusChanged,
    required this.onToggleUnassigned,
  });

  final TextEditingController searchController;
  final WasteReportStatus? selectedStatus;
  final bool onlyUnassigned;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<WasteReportStatus?> onStatusChanged;
  final ValueChanged<bool> onToggleUnassigned;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
      borderRadius: AppRadii.lg,
      showBottomBevel: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const ValueKey('authority_search_field'),
            controller: searchController,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: 'Search by incident ID, ward, address, or category',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadii.sm),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('All'),
                selected: selectedStatus == null,
                onSelected: (_) => onStatusChanged(null),
              ),
              for (final s in WasteReportStatus.values)
                FilterChip(
                  key: ValueKey('authority_filter_${s.apiKey}'),
                  label: Text(s.label),
                  selected: selectedStatus == s,
                  onSelected: (_) =>
                      onStatusChanged(selectedStatus == s ? null : s),
                ),
              FilterChip(
                key: const ValueKey('authority_filter_unassigned'),
                label: const Text('Unassigned Team'),
                selected: onlyUnassigned,
                onSelected: onToggleUnassigned,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
