import 'dart:async';
import 'dart:typed_data';

import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/services/camera_service.dart';
import 'package:ecocycle/services/geocoding_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';

final Uint8List _testPng = Uint8List.fromList(<int>[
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

class _FakeGeocoding implements Geocoding {
  _FakeGeocoding(this.placemarks);

  final List<Placemark> placemarks;

  @override
  Future<bool> isPresent() async => true;

  @override
  Future<void> setLocaleIdentifier(String localeIdentifier) async {}

  @override
  Future<List<Location>> locationFromAddress(
    String address, {
    Locale? locale,
  }) async =>
      const [];

  @override
  Future<List<Placemark>> placemarkFromAddress(
    String address, {
    Locale? locale,
  }) async =>
      const [];

  @override
  Future<List<Placemark>> placemarkFromCoordinates(
    double latitude,
    double longitude, {
    Locale? locale,
  }) async =>
      placemarks;
}

class _SequenceLocationService implements LocationService {
  _SequenceLocationService(this.responses);

  final List<LocationFetchResult> responses;
  int _index = 0;

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async {
    final idx = _index < responses.length ? _index : responses.length - 1;
    _index++;
    return responses[idx];
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _DelayedGeocodingService implements GeocodingService {
  final Map<double, Completer<String?>> completers = {};

  @override
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  }) {
    final completer = Completer<String?>();
    completers[latitude] = completer;
    return completer.future;
  }
}

class _StubCameraService implements CameraService {
  @override
  Future<PhotoPickResult> pickPhoto(PhotoSource source) async {
    return PhotoPickResult.success(bytes: _testPng, fileName: 'stub.png');
  }

  @override
  Future<bool> openAppSettings() async => true;
}

void main() {
  test('GpsCoordinates.isValid rejects non-finite and out-of-range coordinates',
      () {
    expect(
      const GpsCoordinates(latitude: 12.9716, longitude: 77.5946).isValid,
      isTrue,
    );
    expect(
      const GpsCoordinates(latitude: 95.0, longitude: 77.5946).isValid,
      isFalse,
    );
    expect(
      const GpsCoordinates(latitude: 12.97, longitude: -181.0).isValid,
      isFalse,
    );
    expect(
      const GpsCoordinates(latitude: double.nan, longitude: 77.59).isValid,
      isFalse,
    );

    final invalidDraft = WasteReportDraft(
      category: WasteCategory.plastic,
      photo: const ReportPhotoAttachment(
        source: PhotoSource.camera,
        fileName: 'a.jpg',
        capturedAtLabel: 'Now',
      ),
      coordinates: const GpsCoordinates(latitude: 91.0, longitude: 0.0),
    );
    expect(invalidDraft.hasValidCoordinates, isFalse);
    expect(invalidDraft.isReadyToSubmit, isFalse);
  });

  test('PlacemarkGeocodingService deduplicates parts and rejects invalid coords',
      () async {
    final service = PlacemarkGeocodingService(
      geocoding: _FakeGeocoding(const [
        Placemark(
          street: '',
          thoroughfare: 'MG Road',
          subLocality: 'Indiranagar',
          locality: 'indiranagar',
          administrativeArea: 'Karnataka',
          postalCode: '560038',
        ),
      ]),
    );

    expect(
      await service.reverseGeocode(latitude: 12.97, longitude: 77.64),
      'MG Road, Indiranagar, Karnataka, 560038',
    );
    expect(
      await service.reverseGeocode(latitude: 99.0, longitude: 77.64),
      isNull,
    );
  });

  testWidgets(
      'ReportWasteScreen ignores stale reverse geocode after GPS refresh and submit',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final locationService = _SequenceLocationService(const [
      LocationFetchResult.success(
        GpsCoordinates(latitude: 12.971111, longitude: 77.591111),
      ),
      LocationFetchResult.success(
        GpsCoordinates(latitude: 12.982222, longitude: 77.592222),
      ),
    ]);
    final geocodingService = _DelayedGeocodingService();
    final reportService = SampleWasteReportService(seedReports: const []);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          cameraService: _StubCameraService(),
          locationService: locationService,
          geocodingService: geocodingService,
          reportService: reportService,
        ),
      ),
    );

    await tester.pump();
    expect(find.text('12.971111'), findsOneWidget);

    // Refresh GPS before first reverseGeocode resolves.
    await tester.ensureVisible(find.text('Refresh GPS Location'));
    await tester.tap(find.text('Refresh GPS Location'));
    await tester.pump();
    expect(find.text('12.982222'), findsOneWidget);

    // Resolve stale first request -> must NOT revert coordinates back to 12.971111.
    geocodingService.completers[12.971111]!.complete('Stale Address Ave');
    await tester.pump();
    expect(find.text('Stale Address Ave'), findsNothing);
    expect(find.text('12.982222'), findsOneWidget);

    // Resolve second request -> updates current address cleanly.
    geocodingService.completers[12.982222]!.complete('Fresh Location Rd');
    await tester.pump();
    expect(find.text('Fresh Location Rd'), findsOneWidget);
  });
}
