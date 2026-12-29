/// Environment-driven Supabase and map layer configuration.
///
/// Supply values at build/run time using `--dart-define`:
/// `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
/// `--dart-define=SATELLITE_TILE_URL=... --dart-define=SATELLITE_ATTRIBUTION=...`
///
/// Never commit or hardcode secret/service-role keys inside source code.
abstract final class SupabaseConfig {
  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Optional licensed satellite tile URL template (must include `{z}`, `{x}`, `{y}`).
  static const String satelliteTileUrlTemplate =
      String.fromEnvironment('SATELLITE_TILE_URL');
  static const String satelliteAttribution =
      String.fromEnvironment('SATELLITE_ATTRIBUTION');

  static const String reportImagesBucket = 'waste-report-images';

  static bool get isConfigured =>
      url.trim().isNotEmpty && anonKey.trim().isNotEmpty;

  static bool get hasSatelliteImagery =>
      isValidTileTemplate(satelliteTileUrlTemplate);

  /// Validates that an external satellite tile URL template uses HTTP(S) and
  /// includes `{z}`, `{x}`, and `{y}` placeholders without embedding defaults.
  static bool isValidTileTemplate(String template) {
    final trimmed = template.trim();
    if (trimmed.isEmpty) return false;
    final hasHttpScheme =
        trimmed.startsWith('https://') || trimmed.startsWith('http://');
    return hasHttpScheme &&
        trimmed.contains('{z}') &&
        trimmed.contains('{x}') &&
        trimmed.contains('{y}');
  }
}
