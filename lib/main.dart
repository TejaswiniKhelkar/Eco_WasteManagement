import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'screens/auth/auth_gate.dart';
import 'screens/main_shell.dart';
import 'screens/welcome_screen.dart';
import 'services/auth_service.dart';
import 'services/location_service.dart';
import 'services/waste_report_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (SupabaseConfig.isConfigured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
    );
  }

  runApp(const EcoCycleApp(showWelcomeScreen: true));
}

/// Root widget for the EcoCycle Smart Waste Management application.
class EcoCycleApp extends StatefulWidget {
  const EcoCycleApp({
    super.key,
    this.showWelcomeScreen = false,
    this.welcomeDuration = const Duration(milliseconds: 1600),
    this.authService,
    this.reportService,
    this.locationService = const GeolocatorLocationService(),
    this.mapTileProvider,
  });

  final bool showWelcomeScreen;
  final Duration welcomeDuration;
  final AuthService? authService;
  final WasteReportService? reportService;
  final LocationService locationService;
  final TileProvider? mapTileProvider;

  @override
  State<EcoCycleApp> createState() => _EcoCycleAppState();
}

class _EcoCycleAppState extends State<EcoCycleApp> {
  late bool _hasCompletedWelcome;

  @override
  void initState() {
    super.initState();
    _hasCompletedWelcome = !widget.showWelcomeScreen;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveAuthService = widget.authService ??
        (SupabaseConfig.isConfigured
            ? SupabaseAuthService(client: Supabase.instance.client)
            : null);

    final mainDestination = effectiveAuthService != null
        ? AuthGate(
            authService: effectiveAuthService,
            locationService: widget.locationService,
            reportService: widget.reportService,
            mapTileProvider: widget.mapTileProvider,
          )
        : MainShell(
            locationService: widget.locationService,
            reportService: widget.reportService,
            mapTileProvider: widget.mapTileProvider,
          );

    return MaterialApp(
      title: 'EcoCycle',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: AnimatedSwitcher(
        duration: AppMotion.medium,
        switchInCurve: AppMotion.standardCurve,
        child: !_hasCompletedWelcome
            ? WelcomeScreen(
                key: const ValueKey<String>('welcome_screen'),
                displayDuration: widget.welcomeDuration,
                onContinue: () {
                  if (!mounted || _hasCompletedWelcome) return;
                  setState(() => _hasCompletedWelcome = true);
                },
              )
            : KeyedSubtree(
                key: const ValueKey<String>('app_root_destination'),
                child: mainDestination,
              ),
      ),
    );
  }
}
