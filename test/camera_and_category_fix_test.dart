import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/screens/report_waste_screen.dart';
import 'package:ecocycle/services/camera_service.dart';
import 'package:ecocycle/services/geocoding_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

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

class _FakeImagePicker extends ImagePicker {
  _FakeImagePicker(this.onGetImage);

  Future<XFile?> Function(ImageSource source) onGetImage;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) =>
      onGetImage(source);

  @override
  Future<LostDataResponse> retrieveLostData() async => LostDataResponse.empty();
}

class _FixedLocationService implements LocationService {
  const _FixedLocationService();

  @override
  Future<LocationFetchResult> fetchCurrentLocation() async {
    return const LocationFetchResult.success(
      GpsCoordinates(
        latitude: 12.971599,
        longitude: 77.594566,
        accuracyMeters: 8,
      ),
    );
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

class _StubGeocodingService implements GeocodingService {
  const _StubGeocodingService();

  @override
  Future<String?> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async =>
      '42 Oakwood Ave, Greenwood';
}

class _ControllableCameraService implements CameraService {
  _ControllableCameraService(this.onPick);

  Future<PhotoPickResult> Function(PhotoSource source) onPick;
  bool appSettingsOpened = false;

  @override
  Future<PhotoPickResult> pickPhoto(PhotoSource source) => onPick(source);

  @override
  Future<bool> openAppSettings() async {
    appSettingsOpened = true;
    return true;
  }
}

void main() {
  group('ImagePickerCameraService platform & permission handling', () {
    test('handles camera granted, cancelled, denied, permanent denial, and no_available_camera',
        () async {
      late Future<XFile?> Function(ImageSource source) handler;
      final fakePicker = _FakeImagePicker((source) => handler(source));
      final service = ImagePickerCameraService(picker: fakePicker);

      // Granted camera capture returns valid bytes.
      handler = (_) async => XFile.fromData(
            _validPng,
            name: 'camera_shot.png',
            mimeType: 'image/png',
          );
      final ok = await service.pickPhoto(PhotoSource.camera);
      expect(ok.isSuccess, isTrue);
      expect(ok.bytes, _validPng);
      expect(ok.fileName, 'ecocycle_capture.jpg');

      // User cancelled capture.
      handler = (_) async => null;
      final cancelled = await service.pickPhoto(PhotoSource.camera);
      expect(cancelled.status, PhotoPickStatus.cancelled);

      // Permission denied.
      handler = (_) => throw PlatformException(code: 'camera_access_denied');
      final denied = await service.pickPhoto(PhotoSource.camera);
      expect(denied.status, PhotoPickStatus.permissionDenied);
      expect(denied.isPermissionIssue, isTrue);

      // Permanently denied.
      handler = (_) => throw PlatformException(
            code: 'camera_access_denied',
            message: 'Camera permission permanently denied.',
          );
      final permDenied = await service.pickPhoto(PhotoSource.camera);
      expect(permDenied.status, PhotoPickStatus.permissionDeniedForever);

      // Unavailable camera (desktop/headless/hardware missing).
      handler = (_) => throw PlatformException(code: 'no_available_camera');
      final unavailable = await service.pickPhoto(PhotoSource.camera);
      expect(unavailable.status, PhotoPickStatus.cameraUnavailable);

      // Unimplemented camera -> graceful unavailable status.
      handler = (_) => throw UnimplementedError('No desktop camera delegate');
      final unimpl = await service.pickPhoto(PhotoSource.camera);
      expect(unimpl.status, PhotoPickStatus.cameraUnavailable);
    });
  });

  group('ReportWasteScreen Camera Web/Fallback & Multi-Category fixes', () {
    testWidgets(
        'supports browser camera capture and gallery upload fallback when web camera fails or is denied',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var webResult = const PhotoPickResult.failure(
        status: PhotoPickStatus.permissionDenied,
        message: 'Browser camera permission was denied.',
      );

      final cameraService = _ControllableCameraService((source) async {
        expect(source, PhotoSource.gallery);
        return PhotoPickResult.success(
          bytes: _validPng,
          fileName: 'web_gallery_fallback.png',
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: ReportWasteScreen(
            isWebOverride: true,
            cameraService: cameraService,
            locationService: const _FixedLocationService(),
            geocodingService: const _StubGeocodingService(),
            webCameraCapture: (_) async => webResult,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Browser camera denied -> shows error + "Use Gallery Instead" fallback.
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();
      expect(
        find.text('Browser camera permission was denied.'),
        findsWidgets,
      );
      expect(find.text('Use Gallery Instead'), findsOneWidget);

      // Tapping fallback triggers gallery upload cleanly.
      await tester.tap(find.text('Use Gallery Instead'));
      await tester.pumpAndSettle();
      expect(find.text('web_gallery_fallback.png'), findsOneWidget);
      expect(find.text('Uploaded from Gallery'), findsOneWidget);

      // Clear & test direct browser camera capture succeeding.
      await tester.tap(find.byTooltip('Remove photo'));
      await tester.pumpAndSettle();

      webResult = PhotoPickResult.success(
        bytes: _validPng,
        fileName: 'browser_webcam.jpg',
      );
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();

      expect(find.text('browser_webcam.jpg'), findsOneWidget);
      expect(find.text('Captured via Camera'), findsOneWidget);
    });

    testWidgets(
        'allows selecting, deselecting, preserving multiple categories, validates empty category, and submits compatible reports',
        (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      WasteReportDraft? capturedDraft;
      final reportService = SampleWasteReportService(seedReports: const []);
      final cameraService = _ControllableCameraService(
        (_) async => PhotoPickResult.success(
          bytes: _validPng,
          fileName: 'mixed_pile.jpg',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: ReportWasteScreen(
            cameraService: cameraService,
            locationService: const _FixedLocationService(),
            geocodingService: const _StubGeocodingService(),
            reportService: reportService,
            onSubmitDraft: (draft) => capturedDraft = draft,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts with no forced category selected ("Required").
      expect(find.text('Required'), findsNWidgets(2)); // Photo Required + Category Required

      // Attach photo first, leave category empty -> validation blocks submit cleanly.
      await tester.tap(find.text('Capture Photo'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Submit Report'));
      await tester.tap(find.text('Submit Report'));
      await tester.pump();
      expect(
        find.text(
          'Please select at least one waste category before submitting.',
        ),
        findsWidgets,
      );

      // Select Plastic & Organic (multi-select).
      await tester.ensureVisible(find.text('Plastic'));
      await tester.tap(find.text('Plastic'));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.ensureVisible(find.text('Organic'));
      await tester.tap(find.text('Organic'));
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);
      expect(
        find.textContaining('2 compatible reports'),
        findsOneWidget,
      );

      // Deselect Organic, verify Plastic remains, then select E-waste.
      await tester.tap(find.text('Organic'));
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);

      await tester.ensureVisible(find.text('E-waste'));
      await tester.tap(find.text('E-waste'));
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);

      // Preserve selections across responsive layout changes (phone <-> tablet).
      await tester.binding.setSurfaceSize(const Size(1024, 768));
      await tester.pump();
      expect(find.text('2 selected'), findsOneWidget);

      // Submit compatible reports -> saves 1 per category matching backend ENUM.
      await tester.ensureVisible(find.text('Submit Report'));
      await tester.tap(find.text('Submit Report'));
      await tester.pumpAndSettle();

      expect(
        find.text('2 Compatible Reports Submitted'),
        findsOneWidget,
      );
      expect(
        capturedDraft!.categories,
        containsAll([WasteCategory.plastic, WasteCategory.eWaste]),
      );
      expect(
        capturedDraft!.toJson()['categories'],
        ['plastic', 'e_waste'],
      );

      final savedReports = await reportService.fetchReports();
      expect(savedReports, hasLength(2));
      expect(
        savedReports.map((r) => r.category),
        containsAll([WasteCategory.plastic, WasteCategory.eWaste]),
      );
    });
  });
}
