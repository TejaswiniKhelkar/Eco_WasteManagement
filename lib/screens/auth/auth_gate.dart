import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../services/auth_controller.dart';
import '../../services/auth_service.dart';
import '../../services/location_service.dart';
import '../../services/ward_analytics_service.dart';
import '../../services/ward_trends_service.dart';
import '../../services/waste_report_service.dart';
import '../cleanliness_dashboard_screen.dart';
import '../main_shell.dart';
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
  });

  final AuthService authService;
  final LocationService locationService;
  final WasteReportService? reportService;
  final TileProvider? mapTileProvider;
  final WardAnalyticsService? wardAnalyticsService;
  final WardTrendsService? wardTrendsService;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final AuthController _controller;
  bool _allowCitizenWorkspaceSwitch = false;
  AuthLifecycleState? _lastState;

  @override
  void initState() {
    super.initState();
    _controller = AuthController(authService: widget.authService);
    _lastState = _controller.state;
    _controller.addListener(_onControllerChanged);
    _controller.initialize();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final nextState = _controller.state;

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
          );
        }

        return PrivilegedWorkspaceScreen(
          key: ValueKey<String>('privileged_shell_${session.userId}'),
          session: session,
          controller: _controller,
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
          onOpenCitizenMode: session.isCitizen
              ? () => setState(() => _allowCitizenWorkspaceSwitch = true)
              : null,
        );
    }
  }
}
