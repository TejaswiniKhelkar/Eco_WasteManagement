import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/models/waste_report.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/screens/reports_screen.dart';
import 'package:ecocycle/services/camera_service.dart';
import 'package:ecocycle/services/geocoding_service.dart';
import 'package:ecocycle/services/image_compression_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final Uint8List _validTestPng = Uint8List.fromList(<int>[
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

class _FakeCameraService implements CameraService {
  _FakeCameraService({
    required this.onPick,
  });

  Future<PhotoPickResult> Function(PhotoSource source) onPick;
  bool openedSettings = false;

  @override
  Future<PhotoPickResult> pickPhoto(PhotoSource source) => onPick(source);

  @override
  Future<bool> openAppSettings() async {
    openedSettings = true;
    return true;
  }
}

class _FakeImageCompressionService implements ImageCompressionService {
  _FakeImageCompressionService({
    this.shouldFallback = false,
  });

  final bool shouldFallback;
  final List<String?> cleanedPaths = [];

  @override
  Future<ImageCompressionResult> compressImage({
    required Uint8List sourceBytes,
    required String fileName,
    String? tempPath,
  }) async {
    await cleanupTemporaryFile(tempPath);
    if (shouldFallback) {
      return ImageCompressionResult(
        bytes: sourceBytes,
        fileName: fileName,
        originalSizeBytes: sourceBytes.length,
        compressedSizeBytes: sourceBytes.length,
        wasCompressed: false,
        note: 'Compression unavailable; original image kept',
      );
    }
    return ImageCompressionResult(
      bytes: sourceBytes,
      fileName: 'compressed_$fileName',
      originalSizeBytes: sourceBytes.length * 4,
      compressedSizeBytes: sourceBytes.length,
      wasCompressed: true,
      note: 'Resized & compressed',
    );
  }

  @override
  Future<void> cleanupTemporaryFile(String? path) async {
    cleanedPaths.add(path);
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

class _FakeGeocodingService implements GeocodingService {
  _FakeGeocodingService(this.address);

  String? address;

  @override
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async =>
      address;
}

void main() {
  testWidgets(
      'P1 photo capture, compression, reverse geocoding, and local submission flow',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final cameraService = _FakeCameraService(
      onPick: (source) async => PhotoPickResult.success(
        bytes: _validTestPng,
        fileName: source == PhotoSource.camera ? 'cam.png' : 'gal.png',
        tempPath: '/tmp/raw_cam.png',
      ),
    );
    final compressionService = _FakeImageCompressionService();
    final locationService = _FakeLocationService(
      const LocationFetchResult.success(
        GpsCoordinates(
          latitude: 12.971599,
          longitude: 77.594566,
          accuracyMeters: 6,
          areaLabel: 'Live GPS • Accuracy ~6m',
        ),
      ),
    );
    final geocodingService = _FakeGeocodingService(
      '42 Oakwood Ave, Greenwood, 560001',
    );
    final reportService = SampleWasteReportService(seedReports: const []);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          cameraService: cameraService,
          compressionService: compressionService,
          locationService: locationService,
          geocodingService: geocodingService,
          reportService: reportService,
        ),
      ),
    );

    // GPS & reverse-geocoded readable address + mini map preview & confirmation.
    await tester.pumpAndSettle();
    expect(find.text('12.971599'), findsOneWidget);
    expect(find.text('77.594566'), findsOneWidget);
    expect(find.text('42 Oakwood Ave, Greenwood, 560001'), findsOneWidget);
    expect(find.text('Mini Map Preview'), findsOneWidget);
    expect(
      find.text('Location confirmed for waste report pin'),
      findsOneWidget,
    );
    expect(find.text('Refresh GPS Location'), findsOneWidget);

    // Validation blocks incomplete submission without a photo.
    await tester.ensureVisible(find.text('Submit Report'));
    await tester.tap(find.text('Submit Report'));
    await tester.pump();
    expect(
      find.text('Please attach a waste photo before submitting.'),
      findsOneWidget,
    );

    // Capture photo via camera -> compresses & cleans temp file -> shows preview.
    await tester.ensureVisible(find.text('Capture Photo'));
    await tester.tap(find.text('Capture Photo'));
    await tester.pumpAndSettle();

    expect(find.text('compressed_cam.png'), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(compressionService.cleanedPaths, contains('/tmp/raw_cam.png'));

    // Select Plastic & add description, then submit.
    await tester.ensureVisible(find.text('Plastic'));
    await tester.tap(find.text('Plastic'));
    await tester.pump();

    await tester.ensureVisible(find.byType(TextField));
    await tester.enterText(
      find.byType(TextField),
      'Pile of bottles near bus shelter.',
    );
    await tester.pump();

    await tester.ensureVisible(find.text('Submit Report'));
    await tester.tap(find.text('Submit Report'));
    await tester.pumpAndSettle();

    expect(find.text('Report Submitted'), findsOneWidget);
    expect(find.text('RPT-1043'), findsOneWidget);
    expect(find.text('Submitted'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Verify report persisted into WasteReportService and renders on ReportsScreen.
    final savedReports = await reportService.fetchReports();
    expect(savedReports, hasLength(1));
    expect(savedReports.single.id, 'RPT-1043');
    expect(savedReports.single.status, WasteReportStatus.submitted);
    expect(savedReports.single.locationLabel, '42 Oakwood Ave, Greenwood, 560001');
    expect(savedReports.single.imageBytes, isNotNull);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportsScreen(
          reportService: reportService,
          onViewReportOnMap: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('RPT-1043'), findsOneWidget);
    expect(find.text('42 Oakwood Ave, Greenwood, 560001'), findsOneWidget);
  });

  testWidgets('P1 handles camera permission denial, compression fallback, and offline geocoding',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var denyCamera = true;
    final cameraService = _FakeCameraService(
      onPick: (source) async {
        if (denyCamera) {
          return const PhotoPickResult.failure(
            status: PhotoPickStatus.permissionDenied,
            message:
                'Camera permission was denied. Enable access in app settings to attach a photo.',
          );
        }
        return PhotoPickResult.success(
          bytes: _validTestPng,
          fileName: 'fallback_gal.png',
        );
      },
    );

    final compressionService = _FakeImageCompressionService(
      shouldFallback: true,
    );
    final locationService = _FakeLocationService(
      const LocationFetchResult.success(
        GpsCoordinates(latitude: 12.971599, longitude: 77.594566),
      ),
    );
    final geocodingService = _FakeGeocodingService(null);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: ReportWasteScreen(
          cameraService: cameraService,
          compressionService: compressionService,
          locationService: locationService,
          geocodingService: geocodingService,
        ),
      ),
    );

    // Auto-captured GPS succeeds while reverse geocoding returns null offline.
    await tester.pumpAndSettle();
    expect(
      find.text('Address unavailable offline • GPS coordinates saved'),
      findsOneWidget,
    );

    // Camera denied -> shows error banner + App Settings button.
    await tester.tap(find.text('Capture Photo'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Camera permission was denied. Enable access in app settings to attach a photo.',
      ),
      findsWidgets,
    );
    await tester.tap(find.text('App Settings').first);
    await tester.pump();
    expect(cameraService.openedSettings, isTrue);

    // Gallery succeeds with compression fallback.
    denyCamera = false;
    await tester.tap(find.text('Upload Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('fallback_gal.png'), findsOneWidget);

    // GPS disabled state shows Location Settings action on refresh.
    locationService.result = const LocationFetchResult.failure(
      status: LocationStatus.serviceDisabled,
      message:
          'Location services are turned off. Enable GPS in your device settings to continue.',
    );
    await tester.ensureVisible(find.text('Refresh GPS Location'));
    await tester.tap(find.text('Refresh GPS Location'));
    await tester.pumpAndSettle();
    expect(find.text('Location Settings'), findsWidgets);
  });

  testWidgets('ReportWasteScreen respects reduced-motion accessibility setting',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final locationService = _FakeLocationService(
      const LocationFetchResult.success(
        GpsCoordinates(latitude: 12.971599, longitude: 77.594566),
      ),
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: ReportWasteScreen(
            locationService: locationService,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Mini Map Preview'), findsOneWidget);
    expect(find.text('Plastic'), findsOneWidget);
    expect(find.text('Submit Report'), findsOneWidget);
  });
}
