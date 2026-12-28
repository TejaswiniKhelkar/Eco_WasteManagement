import 'package:flutter/material.dart';

import '../models/report_waste_models.dart';
import '../models/waste_report.dart';
import '../services/camera_service.dart';
import '../services/geocoding_service.dart';
import '../services/image_compression_service.dart';
import '../services/location_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../utils/report_formatters.dart';
import '../widgets/report_waste/location_capture_card.dart';
import '../widgets/report_waste/photo_evidence_card.dart';
import '../widgets/report_waste/report_description_card.dart';
import '../widgets/report_waste/submit_report_button.dart';
import '../widgets/report_waste/waste_category_selector.dart';

/// Screen for reporting a waste hotspot with real photo capture/compression,
/// category selection, GPS + reverse-geocoded address, and local submission.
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
    this.autoCaptureLocation = true,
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
  final bool autoCaptureLocation;

  @override
  State<ReportWasteScreen> createState() => _ReportWasteScreenState();
}

class _ReportWasteScreenState extends State<ReportWasteScreen> {
  final TextEditingController _descriptionController = TextEditingController();

  late final CameraService _cameraService;
  late final WasteReportService _reportService;

  WasteCategory _selectedCategory = WasteCategory.plastic;
  ReportPhotoAttachment? _attachedPhoto;
  GpsCoordinates? _coordinates;

  bool _isProcessingPhoto = false;
  bool _isPhotoPermissionDenied = false;
  String? _photoErrorMessage;

  bool _isFetchingLocation = false;
  bool _isResolvingAddress = false;
  LocationStatus? _locationStatus;
  String? _locationErrorMessage;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _cameraService = widget.cameraService ?? ImagePickerCameraService();
    _reportService = widget.reportService ?? SampleWasteReportService();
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
        category: _selectedCategory,
        photo: _attachedPhoto,
        coordinates: _coordinates,
        description: _descriptionController.text,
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

    final pickResult = await _cameraService.pickPhoto(source);
    if (!mounted) return;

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
        _isPhotoPermissionDenied =
            pickResult.status == PhotoPickStatus.permissionDenied;
      });
      _showMessage(
        message,
        actionLabel: _isPhotoPermissionDenied ? 'App Settings' : null,
        onAction: _isPhotoPermissionDenied
            ? () => _cameraService.openAppSettings()
            : null,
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

    final overridden = widget.onFetchCoordinates?.call();
    if (overridden != null) {
      setState(() {
        _coordinates = overridden;
        _locationStatus = LocationStatus.success;
        _locationErrorMessage = null;
      });
      return;
    }

    setState(() {
      _isFetchingLocation = true;
      _locationErrorMessage = null;
    });

    final result = await widget.locationService.fetchCurrentLocation();
    if (!mounted) return;

    if (!result.isSuccess || result.coordinates == null) {
      final message =
          result.message ?? 'Unable to fetch GPS location. Please try again.';
      setState(() {
        _isFetchingLocation = false;
        _isResolvingAddress = false;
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
      _locationStatus = result.status;
      _locationErrorMessage = null;
    });
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    final resolvedAddress = await widget.geocodingService.reverseGeocode(
      latitude: captured.latitude,
      longitude: captured.longitude,
    );
    if (!mounted) return;

    setState(() {
      _isResolvingAddress = false;
      if (resolvedAddress != null && resolvedAddress.trim().isNotEmpty) {
        _coordinates = captured.copyWith(address: resolvedAddress);
      }
    });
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

  Future<void> _handleSubmitReport() async {
    if (_isSubmitting || _isProcessingPhoto || _isFetchingLocation) return;

    final draft = _currentDraft;
    if (!draft.isReadyToSubmit) {
      final missing = <String>[
        if (draft.photo == null) 'a waste photo',
        if (draft.coordinates == null) 'your GPS location',
      ].join(' and ');
      _showMessage('Please attach $missing before submitting.');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final submitted = await _reportService.submitReport(draft);
      if (!mounted) return;

      widget.onSubmitDraft?.call(draft);

      setState(() {
        _isSubmitting = false;
        _attachedPhoto = null;
        _coordinates = null;
        _descriptionController.clear();
        _selectedCategory = WasteCategory.plastic;
      });

      await _showSubmissionConfirmationSheet(submitted);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      _showMessage('Could not save report. Please try again.');
    }
  }

  Future<void> _showSubmissionConfirmationSheet(WasteReport report) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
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
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.subtleDivider,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.mintSurface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.verified_rounded,
                        color: AppColors.primaryGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Report Submitted',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Saved to local report history (ready for future Supabase sync).',
                            style: TextStyle(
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
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.scaffoldBackground,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.subtleDivider),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SummaryRow(label: 'Report ID', value: report.id),
                      const SizedBox(height: 8),
                      _SummaryRow(label: 'Status', value: report.status.label),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Category',
                        value: report.category.label,
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Location',
                        value: report.locationLabel ??
                            ReportFormatters.formatCoordinates(
                              report.latitude,
                              report.longitude,
                            ),
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Coordinates',
                        value: ReportFormatters.formatCoordinates(
                          report.latitude,
                          report.longitude,
                        ),
                      ),
                      if (report.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _SummaryRow(
                          label: 'Description',
                          value: report.description.trim(),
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
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.deepForest,
                            side: const BorderSide(
                              color: AppColors.softMintBorder,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text(
                            'View Reports',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryGreen,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Done',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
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

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: AppColors.scaffoldBackground,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.of(context).maybePop(),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: AppColors.textPrimary,
                size: 20,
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
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.textPrimary,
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
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: draft.isReadyToSubmit
                    ? AppColors.mintSurface
                    : AppColors.scaffoldBackground,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: draft.isReadyToSubmit
                      ? AppColors.softMintBorder
                      : AppColors.subtleDivider,
                ),
              ),
              child: Text(
                draft.isReadyToSubmit ? 'Ready' : 'Draft',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: draft.isReadyToSubmit
                      ? AppColors.deepForest
                      : AppColors.textMuted,
                ),
              ),
            ),
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppColors.subtleDivider),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth >= 600 ? 28.0 : 20.0;
            final isWideLayout = constraints.maxWidth >= 840;

            final photoCard = PhotoEvidenceCard(
              photo: _attachedPhoto,
              isProcessing: _isProcessingPhoto,
              errorMessage: _photoErrorMessage,
              onOpenSettings: _isPhotoPermissionDenied
                  ? () => _cameraService.openAppSettings()
                  : null,
              onCaptureCamera: () => _handlePickPhoto(PhotoSource.camera),
              onUploadGallery: () => _handlePickPhoto(PhotoSource.gallery),
              onClearPhoto: _handleClearPhoto,
            );

            final categoryCard = WasteCategorySelector(
              selectedCategory: _selectedCategory,
              onCategorySelected: (category) {
                setState(() {
                  _selectedCategory = category;
                });
              },
            );

            final locationCard = LocationCaptureCard(
              coordinates: _coordinates,
              isLoading: _isFetchingLocation,
              isResolvingAddress: _isResolvingAddress,
              errorMessage: _locationErrorMessage,
              isPermanentlyDenied:
                  _locationStatus == LocationStatus.permissionDeniedForever,
              onOpenSettings: _openSettingsForStatus(_locationStatus),
              settingsActionLabel: _settingsLabelForStatus(_locationStatus),
              onCaptureLocation: _handleCaptureLocation,
            );

            final descriptionCard = ReportDescriptionCard(
              controller: _descriptionController,
            );

            final submitButton = SubmitReportButton(
              isReady: draft.isReadyToSubmit,
              isSubmitting: _isSubmitting,
              onPressed: _handleSubmitReport,
            );

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    20,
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
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  photoCard,
                                  const SizedBox(height: 16),
                                  locationCard,
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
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
