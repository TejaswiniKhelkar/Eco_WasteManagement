import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/report_waste_models.dart';
import '../models/ward_geospatial_models.dart';
import '../models/waste_report.dart';
import '../services/authority_discovery_service.dart';
import '../services/camera_service.dart';
import '../services/geocoding_service.dart';
import '../services/image_compression_service.dart';
import '../services/location_service.dart';
import '../services/local_ward_geospatial_service.dart';
import '../services/supabase_ward_geospatial_service.dart';
import '../services/ward_geospatial_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../utils/report_formatters.dart';
import '../utils/web_camera_capture.dart';
import '../widgets/design_system/design_system.dart';
import '../widgets/report_waste/location_capture_card.dart';
import '../widgets/report_waste/nearby_authorities_card.dart';
import '../widgets/report_waste/photo_evidence_card.dart';
import '../widgets/report_waste/report_description_card.dart';
import '../widgets/report_waste/submit_report_button.dart';
import '../widgets/report_waste/waste_category_selector.dart';

/// 3D-inspired screen for reporting a waste hotspot with real photo
/// capture/compression, category selection, GPS + mini map preview +
/// reverse-geocoded address, and local/backend submission.
class ReportWasteScreen extends StatefulWidget {
  const ReportWasteScreen({
    super.key,
    this.onPickPhoto,
    this.onFetchCoordinates,
    this.onSubmitDraft,
    this.onViewReports,
    this.cameraService,
    this.compressionService = const FlutterImageCompressionService(),
    this.locationService = const GeolocatorLocationService(),
    this.geocodingService = const PlacemarkGeocodingService(),
    this.reportService,
    this.authorityDiscoveryService,
    this.wardGeospatialService,
    this.autoCaptureLocation = true,
    this.mapTileProvider,
    this.webCameraCapture,
    this.isWebOverride,
  });

  final ReportPhotoAttachment? Function(PhotoSource source)? onPickPhoto;
  final GpsCoordinates? Function()? onFetchCoordinates;
  final ValueChanged<WasteReportDraft>? onSubmitDraft;
  final VoidCallback? onViewReports;
  final CameraService? cameraService;
  final ImageCompressionService compressionService;
  final LocationService locationService;
  final GeocodingService geocodingService;
  final WasteReportService? reportService;
  final AuthorityDiscoveryService? authorityDiscoveryService;
  final WardGeospatialService? wardGeospatialService;
  final bool autoCaptureLocation;
  final TileProvider? mapTileProvider;
  final Future<PhotoPickResult> Function(BuildContext context)? webCameraCapture;
  final bool? isWebOverride;

  @override
  State<ReportWasteScreen> createState() => _ReportWasteScreenState();
}

class _ReportWasteScreenState extends State<ReportWasteScreen> {
  final TextEditingController _descriptionController = TextEditingController();

  late final CameraService _cameraService;
  late final WasteReportService _reportService;
  late final AuthorityDiscoveryService _authorityDiscoveryService;
  late final WardGeospatialService _wardGeospatialService;

  Set<WasteCategory> _selectedCategories = <WasteCategory>{};
  String? _categoryErrorMessage;
  ReportPhotoAttachment? _attachedPhoto;
  GpsCoordinates? _coordinates;

  bool _isProcessingPhoto = false;
  bool _isPhotoPermissionDenied = false;
  String? _photoErrorMessage;

  bool _isFetchingLocation = false;
  bool _isResolvingAddress = false;
  bool _isLocationConfirmed = false;
  LocationStatus? _locationStatus;
  String? _locationErrorMessage;
  int _locationRequestSequence = 0;

  bool _isDetectingWard = false;
  WardDetectionResult? _wardDetectionResult;
  int _wardRequestSequence = 0;

  bool _isDiscoveringAuthorities = false;
  AuthorityDiscoveryResult? _authorityResult;
  int _authorityRequestSequence = 0;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _cameraService = widget.cameraService ?? ImagePickerCameraService();
    _reportService = widget.reportService ?? SampleWasteReportService();
    _authorityDiscoveryService = widget.authorityDiscoveryService ??
        (SupabaseConfig.isConfigured
            ? SupabaseAuthorityDiscoveryService(
                client: Supabase.instance.client,
              )
            : const UnconfiguredAuthorityDiscoveryService());
    _wardGeospatialService = widget.wardGeospatialService ??
        ((SupabaseConfig.isConfigured && widget.reportService == null)
            ? SupabaseWardGeospatialService(client: Supabase.instance.client)
            : LocalWardGeospatialService(reportService: _reportService));
    if (widget.autoCaptureLocation) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handleCaptureLocation(showErrorSnackBar: false);
        }
      });
    }
  }

  @override
  void dispose() {
    widget.compressionService.cleanupTemporaryFile(_attachedPhoto?.localPath);
    _descriptionController.dispose();
    super.dispose();
  }

  WasteReportDraft get _currentDraft => WasteReportDraft(
        categories: _selectedCategories.toList(growable: false),
        photo: _attachedPhoto,
        coordinates: _coordinates,
        description: _descriptionController.text,
        wardId: _wardDetectionResult?.wardId,
        wardName: _wardDetectionResult?.wardName,
      );

  Future<void> _handlePickPhoto(PhotoSource source) async {
    if (_isProcessingPhoto || _isSubmitting) return;

    final overridden = widget.onPickPhoto?.call(source);
    if (overridden != null) {
      setState(() {
        _attachedPhoto = overridden;
        _photoErrorMessage = null;
        _isPhotoPermissionDenied = false;
      });
      return;
    }

    setState(() {
      _isProcessingPhoto = true;
      _photoErrorMessage = null;
      _isPhotoPermissionDenied = false;
    });

    final useWebCamera =
        source == PhotoSource.camera &&
        (widget.isWebOverride ?? kIsWeb) &&
        (widget.cameraService == null || widget.webCameraCapture != null);

    final pickResult = useWebCamera
        ? await (widget.webCameraCapture ?? openWebCameraCaptureDialog)(context)
        : await _cameraService.pickPhoto(source);
    if (!mounted) return;

    // If user switched directly to gallery upload inside the browser camera modal,
    // clear busy state and launch gallery upload seamlessly.
    if (useWebCamera &&
        pickResult.status == PhotoPickStatus.cameraUnavailable &&
        (pickResult.message ?? '').contains('Switched to image upload fallback')) {
      setState(() {
        _isProcessingPhoto = false;
      });
      await _handlePickPhoto(PhotoSource.gallery);
      return;
    }

    if (pickResult.status == PhotoPickStatus.cancelled) {
      setState(() {
        _isProcessingPhoto = false;
      });
      return;
    }

    if (!pickResult.isSuccess || pickResult.bytes == null) {
      final message =
          pickResult.message ?? 'Could not select an image. Please try again.';
      setState(() {
        _isProcessingPhoto = false;
        _photoErrorMessage = message;
        _isPhotoPermissionDenied = pickResult.isPermissionIssue;
      });
      _showMessage(
        message,
        actionLabel: _isPhotoPermissionDenied
            ? 'App Settings'
            : (source == PhotoSource.camera ? 'Use Gallery' : null),
        onAction: _isPhotoPermissionDenied
            ? () => _cameraService.openAppSettings()
            : (source == PhotoSource.camera
                ? () => _handlePickPhoto(PhotoSource.gallery)
                : null),
      );
      return;
    }

    final compressionResult = await widget.compressionService.compressImage(
      sourceBytes: pickResult.bytes!,
      fileName: pickResult.fileName ?? 'ecocycle_photo.jpg',
      tempPath: pickResult.tempPath,
    );

    if (!mounted) return;

    final previousPath = _attachedPhoto?.localPath;
    if (previousPath != null) {
      await widget.compressionService.cleanupTemporaryFile(previousPath);
    }

    if (!mounted) return;

    setState(() {
      _isProcessingPhoto = false;
      _photoErrorMessage = null;
      _isPhotoPermissionDenied = false;
      _attachedPhoto = ReportPhotoAttachment(
        source: source,
        fileName: compressionResult.fileName,
        capturedAtLabel: 'Just now',
        previewBytes: compressionResult.bytes,
        originalSizeBytes: compressionResult.originalSizeBytes,
        compressedSizeBytes: compressionResult.compressedSizeBytes,
        compressionNote: compressionResult.note,
      );
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  void _handleClearPhoto() {
    if (_isProcessingPhoto || _isSubmitting) return;
    final previousPath = _attachedPhoto?.localPath;
    widget.compressionService.cleanupTemporaryFile(previousPath);
    setState(() {
      _attachedPhoto = null;
      _photoErrorMessage = null;
      _isPhotoPermissionDenied = false;
    });
  }

  Future<void> _handleCaptureLocation({bool showErrorSnackBar = true}) async {
    if (_isFetchingLocation || _isSubmitting) return;

    final requestId = ++_locationRequestSequence;

    final overridden = widget.onFetchCoordinates?.call();
    if (overridden != null) {
      setState(() {
        _isResolvingAddress = false;
        _coordinates = overridden;
        _isLocationConfirmed = overridden.isValid;
        _locationStatus = LocationStatus.success;
        _locationErrorMessage = null;
      });
      if (overridden.isValid) {
        _detectWardForCoordinates(overridden);
        _discoverNearbyAuthorities(overridden);
      }
      return;
    }

    _authorityRequestSequence++;
    _wardRequestSequence++;
    setState(() {
      _isFetchingLocation = true;
      _isResolvingAddress = false;
      _isLocationConfirmed = false;
      _isDetectingWard = false;
      _wardDetectionResult = null;
      _isDiscoveringAuthorities = false;
      _authorityResult = null;
      _locationErrorMessage = null;
    });

    final result = await widget.locationService.fetchCurrentLocation();
    if (!mounted || requestId != _locationRequestSequence) return;

    if (!result.isSuccess ||
        result.coordinates == null ||
        !result.coordinates!.isValid) {
      final message =
          result.message ?? 'Unable to fetch GPS location. Please try again.';
      setState(() {
        _isFetchingLocation = false;
        _isResolvingAddress = false;
        _isLocationConfirmed = _coordinates?.isValid ?? false;
        _locationStatus = result.status;
        _locationErrorMessage = message;
      });

      if (showErrorSnackBar) {
        _showMessage(
          message,
          actionLabel: _settingsLabelForStatus(result.status),
          onAction: _openSettingsForStatus(result.status),
        );
      }
      return;
    }

    final captured = result.coordinates!;
    setState(() {
      _isFetchingLocation = false;
      _isResolvingAddress = true;
      _coordinates = captured;
      _isLocationConfirmed = true;
      _locationStatus = result.status;
      _locationErrorMessage = null;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _detectWardForCoordinates(captured);
    _discoverNearbyAuthorities(captured);

    final resolvedAddress = await widget.geocodingService.reverseGeocode(
      latitude: captured.latitude,
      longitude: captured.longitude,
    );
    if (!mounted || requestId != _locationRequestSequence) return;

    setState(() {
      _isResolvingAddress = false;
      if (resolvedAddress != null && resolvedAddress.trim().isNotEmpty) {
        _coordinates = captured.copyWith(address: resolvedAddress);
      }
    });
  }

  Future<void> _detectWardForCoordinates(GpsCoordinates coordinates) async {
    if (!coordinates.isValid) return;
    final requestId = ++_wardRequestSequence;
    setState(() {
      _isDetectingWard = true;
    });

    final result = await _wardGeospatialService.detectWard(
      latitude: coordinates.latitude,
      longitude: coordinates.longitude,
    );
    if (!mounted || requestId != _wardRequestSequence) return;

    setState(() {
      _isDetectingWard = false;
      _wardDetectionResult = result;
    });
  }

  Future<void> _discoverNearbyAuthorities([GpsCoordinates? target]) async {
    final coordinates = target ?? _coordinates;
    if (coordinates == null || !coordinates.isValid || !_isLocationConfirmed) {
      return;
    }

    final requestId = ++_authorityRequestSequence;
    setState(() {
      _isDiscoveringAuthorities = true;
    });

    final discoveryResult =
        await _authorityDiscoveryService.discoverNearbyAuthorities(
      latitude: coordinates.latitude,
      longitude: coordinates.longitude,
      radiusMeters: 20000,
    );

    if (!mounted || requestId != _authorityRequestSequence) return;
    setState(() {
      _isDiscoveringAuthorities = false;
      _authorityResult = discoveryResult;
    });
  }

  void _handleConfirmLocation() {
    final coordinates = _coordinates;
    if (coordinates == null || !coordinates.isValid) return;
    setState(() {
      _isLocationConfirmed = true;
    });
    _discoverNearbyAuthorities(coordinates);
  }

  String _settingsLabelForStatus(LocationStatus? status) {
    if (status == LocationStatus.serviceDisabled) {
      return 'Location Settings';
    }
    return 'App Settings';
  }

  VoidCallback? _openSettingsForStatus(LocationStatus? status) {
    if (status == LocationStatus.permissionDeniedForever) {
      return () {
        widget.locationService.openAppSettings();
      };
    }
    if (status == LocationStatus.serviceDisabled) {
      return () {
        widget.locationService.openLocationSettings();
      };
    }
    return null;
  }

  void _showMessage(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: AppColors.mintSurface,
                  onPressed: onAction,
                )
              : null,
        ),
      );
  }

  void _toggleCategory(WasteCategory category) {
    setState(() {
      if (_selectedCategories.contains(category)) {
        _selectedCategories = {..._selectedCategories}..remove(category);
      } else {
        _selectedCategories = {..._selectedCategories, category};
      }
      if (_selectedCategories.isNotEmpty) {
        _categoryErrorMessage = null;
      }
    });
  }

  Future<void> _handleSubmitReport() async {
    if (_isSubmitting || _isProcessingPhoto || _isFetchingLocation) return;

    final draft = _currentDraft;
    if (draft.photo == null || !draft.hasValidCoordinates) {
      final missing = <String>[
        if (draft.photo == null) 'a waste photo',
        if (!draft.hasValidCoordinates) 'your GPS location',
      ].join(' and ');
      _showMessage('Please attach $missing before submitting.');
      return;
    }

    if (!draft.hasSelectedCategory) {
      const message =
          'Please select at least one waste category before submitting.';
      setState(() {
        _categoryErrorMessage = message;
      });
      _showMessage(message);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _categoryErrorMessage = null;
    });

    try {
      final compatibleDrafts = draft.toSingleCategoryDrafts();
      final submittedReports = <WasteReport>[];
      for (final singleDraft in compatibleDrafts) {
        final created = await _reportService.submitReport(singleDraft);
        submittedReports.add(created);
      }
      if (!mounted) return;

      widget.onSubmitDraft?.call(draft);

      _locationRequestSequence++;
      _authorityRequestSequence++;
      setState(() {
        _isSubmitting = false;
        _isResolvingAddress = false;
        _isLocationConfirmed = false;
        _isDiscoveringAuthorities = false;
        _authorityResult = null;
        _attachedPhoto = null;
        _coordinates = null;
        _descriptionController.clear();
        _selectedCategories = <WasteCategory>{};
        _categoryErrorMessage = null;
      });

      await _showSubmissionConfirmationSheet(submittedReports);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      _showMessage('Could not save report. Please try again.');
    }
  }

  Future<void> _showSubmissionConfirmationSheet(List<WasteReport> reports) {
    final primaryReport = reports.first;
    final isMulti = reports.length > 1;
    final reportIdsLabel = reports.map((r) => r.id).join(', ');
    final categoriesLabel = reports.map((r) => r.category.label).join(', ');

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.subtleDivider,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: AppGradients.forestBadge3d,
                        borderRadius: BorderRadius.circular(AppRadii.md),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.deepForest.withValues(alpha: 0.22),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.verified_rounded,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMulti
                                ? '${reports.length} Compatible Reports Submitted'
                                : 'Report Submitted',
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isMulti
                                ? 'Saved 1 report per selected waste category to match backend schema.'
                                : 'Saved to local report history (ready for future Supabase sync).',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                EcoLayeredCard(
                  gradient: AppGradients.mintHeroSurface,
                  borderRadius: AppRadii.lg,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SummaryRow(
                        label: isMulti ? 'Report IDs' : 'Report ID',
                        value: reportIdsLabel,
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Status',
                        value: primaryReport.status.label,
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: isMulti ? 'Categories' : 'Category',
                        value: categoriesLabel,
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Location',
                        value: primaryReport.locationLabel ??
                            ReportFormatters.formatCoordinates(
                              primaryReport.latitude,
                              primaryReport.longitude,
                            ),
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Coordinates',
                        value: ReportFormatters.formatCoordinates(
                          primaryReport.latitude,
                          primaryReport.longitude,
                        ),
                      ),
                      if (primaryReport.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _SummaryRow(
                          label: 'Description',
                          value: primaryReport.description.trim(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (widget.onViewReports != null) ...[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            Navigator.of(context).maybePop();
                            widget.onViewReports!();
                          },
                          child: const Text('View Reports'),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: const Text('Done'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = _currentDraft;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final completedSteps =
        (draft.photo != null ? 1 : 0) +
        (draft.hasSelectedCategory ? 1 : 0) +
        (draft.coordinates != null ? 1 : 0);

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: AppColors.glassWhite,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: EcoPressScale(
            listenOnly: true,
            child: Material(
              color: AppColors.mintSurface,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(context).maybePop(),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.deepForest,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Report Waste',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.35,
                color: AppColors.deepForest,
              ),
            ),
            Text(
              'EcoCycle Community Reporting',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: EcoGlassSurface(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              tintColor: draft.isReadyToSubmit
                  ? AppColors.mintSurface
                  : AppColors.scaffoldBackground,
              borderColor: draft.isReadyToSubmit
                  ? AppColors.softMintBorder
                  : AppColors.subtleDivider,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: draft.isReadyToSubmit
                          ? AppColors.primaryGreen
                          : AppColors.textMuted,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    draft.isReadyToSubmit ? 'Ready' : 'Draft',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: draft.isReadyToSubmit
                          ? AppColors.deepForest
                          : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: Container(
            height: 4,
            color: AppColors.subtleDivider.withValues(alpha: 0.6),
            alignment: Alignment.centerLeft,
            child: AnimatedFractionallySizedBox(
              duration: disableAnimations ? Duration.zero : AppMotion.medium,
              curve: AppMotion.standardCurve,
              widthFactor: completedSteps / 3.0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: AppGradients.emeraldCta,
                ),
              ),
            ),
          ),
        ),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AppGradients.screenBackdrop,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPadding =
                  constraints.maxWidth >= 600 ? 28.0 : 20.0;
              final isWideLayout = constraints.maxWidth >= 840;

              final photoCard = EcoEntranceTransition(
                order: 0,
                child: PhotoEvidenceCard(
                  photo: _attachedPhoto,
                  isProcessing: _isProcessingPhoto,
                  errorMessage: _photoErrorMessage,
                  onOpenSettings: _isPhotoPermissionDenied
                      ? () => _cameraService.openAppSettings()
                      : null,
                  onCaptureCamera: () => _handlePickPhoto(PhotoSource.camera),
                  onUploadGallery: () => _handlePickPhoto(PhotoSource.gallery),
                  onClearPhoto: _handleClearPhoto,
                ),
              );

              final categoryCard = EcoEntranceTransition(
                order: 1,
                child: WasteCategorySelector(
                  selectedCategories: _selectedCategories,
                  onCategoryToggled: _toggleCategory,
                  errorMessage: _categoryErrorMessage,
                ),
              );

              final locationCard = EcoEntranceTransition(
                order: 2,
                child: LocationCaptureCard(
                  coordinates: _coordinates,
                  isLoading: _isFetchingLocation,
                  isResolvingAddress: _isResolvingAddress,
                  isConfirmed: _isLocationConfirmed,
                  onConfirmLocation: _handleConfirmLocation,
                  errorMessage: _locationErrorMessage,
                  isPermanentlyDenied:
                      _locationStatus == LocationStatus.permissionDeniedForever,
                  onOpenSettings: _openSettingsForStatus(_locationStatus),
                  settingsActionLabel: _settingsLabelForStatus(_locationStatus),
                  onCaptureLocation: _handleCaptureLocation,
                  mapTileProvider: widget.mapTileProvider,
                  isDetectingWard: _isDetectingWard,
                  wardDetectionResult: _wardDetectionResult,
                ),
              );

              final authoritiesCard = EcoEntranceTransition(
                order: 3,
                child: NearbyAuthoritiesCard(
                  hasValidCoordinates: draft.hasValidCoordinates,
                  isLocationConfirmed: _isLocationConfirmed,
                  isLoading: _isDiscoveringAuthorities,
                  result: _authorityResult,
                  onRetry: () {
                    if (!_isLocationConfirmed) {
                      _handleConfirmLocation();
                    } else {
                      _discoverNearbyAuthorities();
                    }
                  },
                ),
              );

              final descriptionCard = EcoEntranceTransition(
                order: 4,
                child: ReportDescriptionCard(
                  controller: _descriptionController,
                ),
              );

              final submitButton = EcoEntranceTransition(
                order: 5,
                child: SubmitReportButton(
                  isReady: draft.isReadyToSubmit,
                  isSubmitting: _isSubmitting,
                  onPressed: _handleSubmitReport,
                ),
              );

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1080),
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      18,
                      horizontalPadding,
                      32,
                    ),
                    child: isWideLayout
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 6,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    photoCard,
                                    const SizedBox(height: 16),
                                    locationCard,
                                    const SizedBox(height: 16),
                                    authoritiesCard,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 18),
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    categoryCard,
                                    const SizedBox(height: 16),
                                    descriptionCard,
                                    const SizedBox(height: 20),
                                    submitButton,
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              photoCard,
                              const SizedBox(height: 16),
                              categoryCard,
                              const SizedBox(height: 16),
                              locationCard,
                              const SizedBox(height: 16),
                              authoritiesCard,
                              const SizedBox(height: 16),
                              descriptionCard,
                              const SizedBox(height: 22),
                              submitButton,
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
