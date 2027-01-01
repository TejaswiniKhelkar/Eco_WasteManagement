import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/supabase_config.dart';
import '../../services/auth_controller.dart';
import '../../services/auth_service.dart';
import '../../services/incident_operations_service.dart';
import '../../services/local_notification_service.dart';
import '../../services/local_ward_geospatial_service.dart';
import '../../services/location_service.dart';
import '../../services/notification_service.dart';
import '../../services/supabase_incident_operations_service.dart';
import '../../services/supabase_notification_service.dart';
import '../../services/supabase_ward_geospatial_service.dart';
import '../../services/ward_analytics_service.dart';
import '../../services/ward_geospatial_service.dart';
import '../../services/ward_trends_service.dart';
import '../../services/waste_report_service.dart';
import '../cleanliness_dashboard_screen.dart';
import '../main_shell.dart';
import '../notifications/notification_center_screen.dart';
import '../operations/admin_boundary_management_screen.dart';
import '../operations/authority_dashboard_screen.dart';
import '../operations/collection_team_workspace_screen.dart';
import 'auth_screen.dart';
import 'auth_status_screens.dart';

/// Root authorization & session router enforcing RBAC before granting access to
/// role-scoped EcoCycle dashboards.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.authService,
    this.locationService = const GeolocatorLocationService(),
    this.reportService,
    this.mapTileProvider,
    this.wardAnalyticsService,
    this.wardTrendsService,
    this.incidentOperationsService,
    this.notificationService,
    this.wardGeospatialService,
  });

  final AuthService authService;
  final LocationService locationService;
  final WasteReportService? reportService;
  final TileProvider? mapTileProvider;
  final WardAnalyticsService? wardAnalyticsService;
  final WardTrendsService? wardTrendsService;
  final IncidentOperationsService? incidentOperationsService;
  final NotificationService? notificationService;
  final WardGeospatialService? wardGeospatialService;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final AuthController _controller;
  late final NotificationService _notificationService;
  late final bool _ownsNotificationService;
  bool _allowCitizenWorkspaceSwitch = false;
  AuthLifecycleState? _lastState;
  String? _lastNotifUserId;

  @override
  void initState() {
    super.initState();
    _controller = AuthController(authService: widget.authService);
    _ownsNotificationService = widget.notificationService == null;
    _notificationService = widget.notificationService ??
        ((SupabaseConfig.isConfigured && widget.reportService == null)
            ? SupabaseNotificationService(client: Supabase.instance.client)
            : LocalNotificationService());
    _lastState = _controller.state;
    _controller.addListener(_onControllerChanged);
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    if (_ownsNotificationService) {
      _notificationService.disposeService();
    } else {
      _notificationService.initializeForSession(null);
    }
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final nextState = _controller.state;

    // Immediately sync notification & realtime subscriptions with auth state.
    if (nextState == AuthLifecycleState.authenticated &&
        _controller.session != null &&
        _controller.session!.resolveAuthorizationError() == null) {
      final session = _controller.session!;
      if (_lastNotifUserId != session.userId) {
        _lastNotifUserId = session.userId;
        _notificationService.initializeForSession(session);
      }
    } else if (nextState != AuthLifecycleState.authenticated &&
        _lastNotifUserId != null) {
      _lastNotifUserId = null;
      _notificationService.initializeForSession(null);
    }

    // Immediately evict pushed protected routes (e.g. ReportWasteScreen,
    // WasteReportDetailsScreen) if the user logs out, expires, or loses auth.
    if (_lastState == AuthLifecycleState.authenticated &&
        nextState != AuthLifecycleState.authenticated) {
      _allowCitizenWorkspaceSwitch = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
      });
    } else if (nextState != AuthLifecycleState.authenticated) {
      _allowCitizenWorkspaceSwitch = false;
    }

    _lastState = nextState;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;

    switch (state) {
      case AuthLifecycleState.initializing:
        return const AuthLoadingScreen(statusLabel: 'Restoring session...');

      case AuthLifecycleState.profileLoading:
        return const AuthLoadingScreen(
          statusLabel: 'Verifying profile & permissions...',
        );

      case AuthLifecycleState.unauthenticated:
      case AuthLifecycleState.sessionExpired:
        return AuthScreen(
          controller: _controller,
          bannerMessage: state == AuthLifecycleState.sessionExpired
              ? (_controller.statusMessage ??
                  'Your session expired. Please sign in again.')
              : null,
        );

      case AuthLifecycleState.profileUnavailable:
        return AuthFailureScreen(
          title: 'Profile Unavailable',
          message: _controller.statusMessage ??
              'Unable to load your profile from the server.',
          onRetry: _controller.reloadProfileAndAuthorization,
          onSignOut: _controller.signOut,
        );

      case AuthLifecycleState.unauthorizedRole:
        return AuthFailureScreen(
          title: 'Access Denied',
          message: _controller.statusMessage ??
              'Your account does not have authorized access for this role.',
          isAccessDenied: true,
          onRetry: _controller.reloadProfileAndAuthorization,
          onSignOut: _controller.signOut,
        );

      case AuthLifecycleState.authenticated:
        final session = _controller.session!;
        final role = session.primaryRole;

        if (role == AppUserRole.citizen ||
            (_allowCitizenWorkspaceSwitch && session.isCitizen)) {
          return MainShell(
            key: ValueKey<String>('citizen_shell_${session.userId}'),
            locationService: widget.locationService,
            reportService: widget.reportService,
            mapTileProvider: widget.mapTileProvider,
            authController: _controller,
            notificationService: _notificationService,
          );
        }

        final opsService = widget.incidentOperationsService ??
            ((SupabaseConfig.isConfigured && widget.reportService == null)
                ? SupabaseIncidentOperationsService(
                    client: Supabase.instance.client,
                  )
                : null);

        return PrivilegedWorkspaceScreen(
          key: ValueKey<String>('privileged_shell_${session.userId}'),
          session: session,
          controller: _controller,
          notificationService: _notificationService,
          onOpenNotifications: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NotificationCenterScreen(
                  session: session,
                  notificationService: _notificationService,
                  operationsService: opsService,
                  reportService: widget.reportService,
                  locationService: widget.locationService,
                  mapTileProvider: widget.mapTileProvider,
                ),
              ),
            );
          },
          onOpenAuthorityDashboard:
              (session.isSuperAdmin || session.isMunicipalAuthority)
                  ? () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => AuthorityDashboardScreen(
                            session: session,
                            operationsService: opsService,
                            notificationService: _notificationService,
                            reportService: widget.reportService,
                            locationService: widget.locationService,
                            mapTileProvider: widget.mapTileProvider,
                          ),
                        ),
                      );
                    }
                  : null,
          onOpenCollectionWorkspace:
              (session.isSuperAdmin || session.isCollectionTeam)
                  ? () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CollectionTeamWorkspaceScreen(
                            session: session,
                            operationsService: opsService,
                            notificationService: _notificationService,
                            reportService: widget.reportService,
                            locationService: widget.locationService,
                            mapTileProvider: widget.mapTileProvider,
                          ),
                        ),
                      );
                    }
                  : null,
          onOpenCleanlinessDashboard: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CleanlinessDashboardScreen(
                  session: session,
                  analyticsService: widget.wardAnalyticsService,
                  trendsService: widget.wardTrendsService,
                  reportService: widget.reportService,
                  locationService: widget.locationService,
                  mapTileProvider: widget.mapTileProvider,
                ),
              ),
            );
          },
          onOpenBoundaryManagement: session.isSuperAdmin
              ? () {
                  final geoService = widget.wardGeospatialService ??
                      ((SupabaseConfig.isConfigured &&
                              widget.reportService == null)
                          ? SupabaseWardGeospatialService(
                              client: Supabase.instance.client,
                            )
                          : LocalWardGeospatialService(
                              reportService: widget.reportService,
                            ));
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdminBoundaryManagementScreen(
                        session: session,
                        geospatialService: geoService,
                        locationService: widget.locationService,
                        mapTileProvider: widget.mapTileProvider,
                      ),
                    ),
                  );
                }
              : null,
          onOpenCitizenMode: session.isCitizen
              ? () => setState(() => _allowCitizenWorkspaceSwitch = true)
              : null,
        );
    }
  }
}
