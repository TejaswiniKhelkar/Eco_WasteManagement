import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'screens/auth/auth_gate.dart';
import 'screens/main_shell.dart';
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

  runApp(const EcoCycleApp());
}

/// Root widget for the EcoCycle Smart Waste Management application.
class EcoCycleApp extends StatelessWidget {
  const EcoCycleApp({
    super.key,
    this.authService,
    this.reportService,
    this.locationService = const GeolocatorLocationService(),
    this.mapTileProvider,
  });

  final AuthService? authService;
  final WasteReportService? reportService;
  final LocationService locationService;
  final TileProvider? mapTileProvider;

  @override
  Widget build(BuildContext context) {
    final effectiveAuthService = authService ??
        (SupabaseConfig.isConfigured
            ? SupabaseAuthService(client: Supabase.instance.client)
            : null);

    return MaterialApp(
      title: 'EcoCycle',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: effectiveAuthService != null
          ? AuthGate(
              authService: effectiveAuthService,
              locationService: locationService,
              reportService: reportService,
              mapTileProvider: mapTileProvider,
            )
          : MainShell(
              locationService: locationService,
              reportService: reportService,
              mapTileProvider: mapTileProvider,
            ),
    );
  }
}
