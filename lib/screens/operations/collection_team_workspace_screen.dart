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
import '../../services/local_incident_operations_service.dart';
import '../../services/location_service.dart';
import '../../services/notification_service.dart';
import '../../services/waste_report_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design_system/design_system.dart';
import '../../widgets/notifications/notification_bell_button.dart';
import '../../widgets/operations/incident_operations_card.dart';
import '../map_screen.dart';
import '../notifications/notification_center_screen.dart';
import 'incident_operations_detail_screen.dart';

enum _TeamQueueTab {
  all('All Assigned'),
  active('Active Cleanup'),
  proofQueue('Pending / Rejected Proof'),
  verified('Verified History');

  const _TeamQueueTab(this.label);

  final String label;
}

/// Collection Team Workspace showing strictly team-assigned incidents,
/// map navigation, pending/rejected proof submissions, and verified work history.
class CollectionTeamWorkspaceScreen extends StatefulWidget {
  const CollectionTeamWorkspaceScreen({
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
  State<CollectionTeamWorkspaceScreen> createState() =>
      _CollectionTeamWorkspaceScreenState();
}

class _CollectionTeamWorkspaceScreenState
    extends State<CollectionTeamWorkspaceScreen> {
  final TextEditingController _searchController = TextEditingController();
  late final IncidentOperationsService _operationsService;
  StreamSubscription<IncidentRealtimeEvent>? _realtimeSub;

  bool _isLoading = true;
  String? _errorMessage;
  bool _isUnauthorized = false;

  List<OperationalIncident> _assignedIncidents = const [];
  _TeamQueueTab _selectedTab = _TeamQueueTab.all;

  bool get _isAuthorized {
    if (widget.session.resolveAuthorizationError() != null) return false;
    return widget.session.isSuperAdmin || widget.session.isCollectionTeam;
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
        if (mounted) _loadTeamTasks();
      });
      _loadTeamTasks();
    } else {
      _isLoading = false;
      _isUnauthorized = true;
      _errorMessage =
          'Collection workspace is restricted to assigned Collection Teams and Administrators.';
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
      _loadTeamTasks();
    }
  }

  Future<void> _loadTeamTasks() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isUnauthorized = false;
    });

    try {
      final list = await _operationsService.fetchTeamIncidents(
        session: widget.session,
      );
      if (!mounted) return;
      setState(() {
        _assignedIncidents = list;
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
        _errorMessage = 'Unable to load collection team tasks.';
        _isLoading = false;
      });
    }
  }

  List<OperationalIncident> get _visibleTasks {
    final q = _searchController.text.trim().toLowerCase();
    return _assignedIncidents.where((inc) {
      switch (_selectedTab) {
        case _TeamQueueTab.all:
          break;
        case _TeamQueueTab.active:
          if (inc.status == WasteReportStatus.resolved ||
              inc.resolution.isPendingVerification) {
            return false;
          }
        case _TeamQueueTab.proofQueue:
          if (!inc.resolution.isPendingVerification &&
              !inc.resolution.isRejected) {
            return false;
          }
        case _TeamQueueTab.verified:
          if (!inc.isVerifiedResolved) return false;
      }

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

  void _openDetail(OperationalIncident inc) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => IncidentOperationsDetailScreen(
          incidentId: inc.incidentId,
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

  void _openMap(OperationalIncident inc) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text('Navigate • ${inc.category.label}'),
          ),
          body: MapScreen(
            isActive: true,
            focusedReport: inc.toFocusedMapReport(),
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
        title: const Text('Collection Team Workspace'),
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
                  key: const ValueKey('team_refresh_button'),
                  tooltip: 'Refresh Tasks',
                  onPressed: _isLoading ? null : _loadTeamTasks,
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
    if (_isLoading && _assignedIncidents.isEmpty) {
      return const Center(
        key: ValueKey('team_workspace_loading'),
        child: CircularProgressIndicator(),
      );
    }

    if (_isUnauthorized || _errorMessage != null) {
      return Center(
        key: ValueKey(
          _isUnauthorized ? 'team_workspace_unauthorized' : 'team_workspace_error',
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
                    _isUnauthorized ? 'Access Denied' : 'Workspace Error',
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
                      onPressed: _loadTeamTasks,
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

    final activeCount = _assignedIncidents
        .where((i) => i.status != WasteReportStatus.resolved)
        .length;
    final proofQueueCount = _assignedIncidents
        .where(
          (i) =>
              i.resolution.isPendingVerification || i.resolution.isRejected,
        )
        .length;
    final verifiedCount =
        _assignedIncidents.where((i) => i.isVerifiedResolved).length;
    final visible = _visibleTasks;

    return RefreshIndicator(
      onRefresh: _loadTeamTasks,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = AppSpacing.xs;
                    final cols = constraints.maxWidth >= 520 ? 3 : 2;
                    final w = (constraints.maxWidth - (gap * (cols - 1))) / cols;
                    final stats = [
                      ('Active Tasks', '$activeCount', AppColors.warningAmber),
                      ('Proof Review/Rejected', '$proofQueueCount', const Color(0xFF0284C7)),
                      ('Verified Cleaned', '$verifiedCount', AppColors.primaryGreen),
                    ];
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final item in stats)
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
                ),
                const SizedBox(height: AppSpacing.md),
                EcoLayeredCard(
                  padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
                  borderRadius: AppRadii.lg,
                  showBottomBevel: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        key: const ValueKey('team_search_field'),
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: 'Search assigned tasks',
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
                          for (final tab in _TeamQueueTab.values)
                            ChoiceChip(
                              key: ValueKey('team_tab_${tab.name}'),
                              label: Text(tab.label),
                              selected: _selectedTab == tab,
                              onSelected: (_) =>
                                  setState(() => _selectedTab = tab),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (visible.isEmpty)
                  EcoLayeredCard(
                    key: const ValueKey('team_workspace_empty'),
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: const Column(
                      children: [
                        Icon(
                          Icons.local_shipping_outlined,
                          size: 36,
                          color: AppColors.textMuted,
                        ),
                        SizedBox(height: AppSpacing.sm),
                        Text(
                          'No Assigned Collection Tasks',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'No assigned incidents match the selected queue tab or search filter.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final inc = visible[index];
                      return IncidentOperationsCard(
                        incident: inc,
                        actionLabel: inc.resolution.isRejected
                            ? 'Resubmit Proof'
                            : (inc.isVerifiedResolved ? 'View Record' : 'Submit Proof'),
                        onTap: () => _openDetail(inc),
                        onOpenMap: () => _openMap(inc),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
