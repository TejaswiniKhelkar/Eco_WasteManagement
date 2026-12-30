import 'dart:typed_data';

import 'package:ecocycle/models/authority_models.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/services/authority_discovery_service.dart';
import 'package:ecocycle/services/camera_service.dart';
import 'package:ecocycle/services/geocoding_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final Uint8List _validPng = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _FakeAuthorityDiscoveryService implements AuthorityDiscoveryService {
  _FakeAuthorityDiscoveryService(this.onDiscover);

  Future<AuthorityDiscoveryResult> Function(
    double latitude,
    double longitude,
    double radiusMeters,
  ) onDiscover;

  int callCount = 0;

  @override
  Future<AuthorityDiscoveryResult> discoverNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  }) {
    callCount++;
    return onDiscover(latitude, longitude, radiusMeters);
  }

  @override
  Future<List<MunicipalAuthority>> findNearbyAuthorities({
    required double latitude,
    required double longitude,
    double radiusMeters = 20000,
  }) async {
    final result = await discoverNearbyAuthorities(
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
    );
    return result.authorities;
  }
}

class _FakeLocationService implements LocationService {
  _FakeLocationService(this.result);

  LocationFetchResult result;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async => result;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _FakeCameraService implements CameraService {
  @override
  Future<PhotoPickResult> pickPhoto(PhotoSource source) async {
    return PhotoPickResult.success(bytes: _validPng, fileName: 'waste.png');
  }

  @override
  Future<bool> openAppSettings() async => true;
}

class _FakeGeocodingService implements GeocodingService {
  _FakeGeocodingService(this.address);

  final String? address;

  @override
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async =>
      address;
}

void main() {
  test('MunicipalAuthority calculates geodesic distance and formats km cleanly',
      () {
    final meters = MunicipalAuthority.calculateDistanceMeters(
      fromLatitude: 12.9716,
      fromLongitude: 77.5946,
      toLatitude: 12.9806,
      toLongitude: 77.5946,
    );

    expect(meters, closeTo(1000, 30));

    const underKm = MunicipalAuthority(
      id: 'a1',
      name: 'Ward Depot',
      authorityType: AuthorityType.collectionService,
      latitude: 12.972,
      longitude: 77.595,
      distanceMeters: 450,
    );
    expect(underKm.formattedDistanceKm, '0.45 km');

    const overKm = MunicipalAuthority(
      id: 'a2',
      name: 'City HQ',
      authorityType: AuthorityType.municipality,
      latitude: 12.99,
      longitude: 77.61,
      distanceMeters: 3450,
    );
    expect(overKm.formattedDistanceKm, '3.5 km');
  });

  test(
      'AuthorityDiscoveryFilter enforces 20km radius, jurisdiction radius, deduplication, and distance sorting',
      () {
    final filtered = AuthorityDiscoveryFilter.process(
      originLatitude: 12.9716,
      originLongitude: 77.5946,
      radiusMeters: 20000,
      rawAuthorities: const [
        MunicipalAuthority(
          id: 'far',
          name: 'Distant Regional Hub',
          authorityType: AuthorityType.municipality,
          latitude: 13.20,
          longitude: 77.5946,
          distanceMeters: 25400,
          serviceRadiusKm: 30,
        ),
        MunicipalAuthority(
          id: 'small-jurisdiction',
          name: 'Narrow Jurisdiction Ward',
          authorityType: AuthorityType.municipality,
          latitude: 13.05,
          longitude: 77.5946,
          distanceMeters: 8500,
          serviceRadiusKm: 5,
        ),
        MunicipalAuthority(
          id: 'inactive',
          name: 'Inactive Office',
          authorityType: AuthorityType.municipality,
          latitude: 12.975,
          longitude: 77.595,
          distanceMeters: 400,
          isActive: false,
        ),
        MunicipalAuthority(
          id: 'a2',
          name: 'Secondary Depot',
          authorityType: AuthorityType.collectionService,
          latitude: 12.99,
          longitude: 77.60,
          distanceMeters: 4200,
          serviceRadiusKm: 20,
        ),
        MunicipalAuthority(
          id: 'a1',
          name: 'Primary Ward Office',
          authorityType: AuthorityType.municipality,
          latitude: 12.975,
          longitude: 77.595,
          distanceMeters: 1200,
          serviceRadiusKm: 20,
        ),
        MunicipalAuthority(
          id: 'a1',
          name: 'Primary Ward Office',
          authorityType: AuthorityType.municipality,
          latitude: 12.975,
          longitude: 77.595,
          distanceMeters: 1800,
          serviceRadiusKm: 20,
        ),
      ],
    );

    expect(filtered.map((a) => a.id).toList(), ['a1', 'a2']);
    expect(filtered.first.distanceMeters, 1200);
  });

  test('UnconfiguredAuthorityDiscoveryService and Filter handle invalid inputs cleanly',
      () async {
    expect(AuthorityDiscoveryFilter.areValidCoordinates(95, 77), isFalse);
    expect(
      AuthorityDiscoveryFilter.process(
        rawAuthorities: const [],
        originLatitude: double.nan,
        originLongitude: 77.5,
      ),
      isEmpty,
    );

    const unconfigured = UnconfiguredAuthorityDiscoveryService();
    final result = await unconfigured.discoverNearbyAuthorities(
      latitude: 12.9716,
      longitude: 77.5946,
    );
    expect(result.status, AuthorityDiscoveryStatus.notConfigured);
    expect(result.authorities, isEmpty);
  });

  testWidgets(
      'ReportWasteScreen integrates 20km authority discovery sorting, empty, network retry, permission error, and submit',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // 1. Permission failure leaves authorities waiting cleanly with zero fake entries.
    final deniedLocation = _FakeLocationService(
      const LocationFetchResult.failure(
        status: LocationStatus.permissionDenied,
        message: 'Location permission denied.',
      ),
    );
    final discoveryService = _FakeAuthorityDiscoveryService(
      (_, _, _) async => const AuthorityDiscoveryResult.success([]),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          locationService: deniedLocation,
          authorityDiscoveryService: discoveryService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Waiting GPS'), findsOneWidget);
    expect(find.text('GPS coordinates required'), findsOneWidget);
    expect(discoveryService.callCount, 0);

    // 2. Network error displays retry action and recovers with empty result.
    var attempt = 0;
    final onlineLocation = _FakeLocationService(
      const LocationFetchResult.success(
        GpsCoordinates(latitude: 12.971599, longitude: 77.594566),
      ),
    );
    final retryingService = _FakeAuthorityDiscoveryService(
      (lat, lon, radius) async {
        attempt++;
        if (attempt == 1) {
          return const AuthorityDiscoveryResult.failure(
            status: AuthorityDiscoveryStatus.networkError,
            message: 'Internet unavailable. Unable to load registered authorities right now.',
          );
        }
        return const AuthorityDiscoveryResult.success([]);
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          key: const ValueKey<String>('retry-screen'),
          locationService: onlineLocation,
          authorityDiscoveryService: retryingService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Offline'), findsOneWidget);
    await tester.ensureVisible(find.text('Retry Search'));
    await tester.tap(find.text('Retry Search'));
    await tester.pumpAndSettle();

    expect(find.text('0 found'), findsOneWidget);
    expect(find.text('No registered authorities within 20 km'), findsOneWidget);

    // 3. Sorted authorities + selective public contact display + report submit.
    final reportService = SampleWasteReportService(seedReports: const []);
    final populatedDiscovery = _FakeAuthorityDiscoveryService(
      (lat, lon, radius) async {
        final processed = AuthorityDiscoveryFilter.process(
          originLatitude: lat,
          originLongitude: lon,
          radiusMeters: radius,
          rawAuthorities: const [
            MunicipalAuthority(
              id: 'auth-far',
              name: 'City Eco Depot',
              authorityType: AuthorityType.collectionService,
              address: 'Industrial Layout',
              latitude: 12.99,
              longitude: 77.61,
              distanceMeters: 4200,
              contactPhone: null,
              contactEmail: null,
            ),
            MunicipalAuthority(
              id: 'auth-near',
              name: 'Ward 4 Sanitation Office',
              authorityType: AuthorityType.municipality,
              address: 'Sector 4 Civic Center',
              latitude: 12.975,
              longitude: 77.596,
              distanceMeters: 850,
              contactPhone: '+91-80-22223333',
              contactEmail: 'ward4@example.org',
            ),
          ],
        );
        return AuthorityDiscoveryResult.success(processed);
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          key: const ValueKey<String>('populated-screen'),
          cameraService: _FakeCameraService(),
          locationService: onlineLocation,
          geocodingService: _FakeGeocodingService('42 Oakwood Ave'),
          reportService: reportService,
          authorityDiscoveryService: populatedDiscovery,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 found'), findsOneWidget);
    expect(find.text('Ward 4 Sanitation Office'), findsOneWidget);
    expect(find.text('0.85 km'), findsOneWidget);
    expect(find.text('City Eco Depot'), findsOneWidget);
    expect(find.text('4.2 km'), findsOneWidget);
    expect(find.text('Sector 4 Civic Center'), findsOneWidget);
    expect(find.text('+91-80-22223333'), findsOneWidget);
    expect(find.text('Nearest'), findsOneWidget);

    // Nearest authority appears above farther authority vertically.
    final nearY = tester.getTopLeft(find.text('Ward 4 Sanitation Office')).dy;
    final farY = tester.getTopLeft(find.text('City Eco Depot')).dy;
    expect(nearY, lessThan(farY));

    // Attach photo, select Plastic category & submit confirmed report.
    await tester.ensureVisible(find.text('Capture Photo'));
    await tester.tap(find.text('Capture Photo'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Plastic'));
    await tester.tap(find.text('Plastic'));
    await tester.pump();

    await tester.ensureVisible(find.text('Submit Report'));
    await tester.tap(find.text('Submit Report'));
    await tester.pumpAndSettle();

    expect(find.text('Report Submitted'), findsOneWidget);
    final saved = await reportService.fetchReports();
    expect(saved, hasLength(1));
    expect(saved.single.latitude, 12.971599);
    expect(saved.single.locationLabel, '42 Oakwood Ave');
    expect(saved.single.status, WasteReportStatus.submitted);
  });
}
