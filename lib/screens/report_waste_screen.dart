import 'package:flutter/material.dart';

import '../models/report_waste_models.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../widgets/report_waste/location_capture_card.dart';
import '../widgets/report_waste/photo_evidence_card.dart';
import '../widgets/report_waste/report_description_card.dart';
import '../widgets/report_waste/submit_report_button.dart';
import '../widgets/report_waste/waste_category_selector.dart';

/// Screen for reporting a waste hotspot with photo, category, GPS, and notes.
///
/// Accepts optional callbacks ([onPickPhoto], [onFetchCoordinates],
/// [onSubmitDraft]) so device plugins and backend services can be wired in
/// later without changing the UI layer.
class ReportWasteScreen extends StatefulWidget {
  const ReportWasteScreen({
    super.key,
    this.onPickPhoto,
    this.onFetchCoordinates,
    this.onSubmitDraft,
    this.locationService = const GeolocatorLocationService(),
  });

  final ReportPhotoAttachment? Function(PhotoSource source)? onPickPhoto;
  final GpsCoordinates? Function()? onFetchCoordinates;
  final ValueChanged<WasteReportDraft>? onSubmitDraft;
  final LocationService locationService;

  @override
  State<ReportWasteScreen> createState() => _ReportWasteScreenState();
}

class _ReportWasteScreenState extends State<ReportWasteScreen> {
  final TextEditingController _descriptionController = TextEditingController();

  WasteCategory _selectedCategory = WasteCategory.plastic;
  ReportPhotoAttachment? _attachedPhoto;
  GpsCoordinates? _coordinates;
  bool _isFetchingLocation = false;
  LocationStatus? _locationStatus;
  String? _locationErrorMessage;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  WasteReportDraft get _currentDraft => WasteReportDraft(
        category: _selectedCategory,
        photo: _attachedPhoto,
        coordinates: _coordinates,
        description: _descriptionController.text,
      );

  void _handlePickPhoto(PhotoSource source) {
    final provided = widget.onPickPhoto?.call(source);
    final attachment = provided ??
        ReportPhotoAttachment(
          source: source,
          fileName: source == PhotoSource.camera
              ? 'ecocycle_cam_01.jpg'
              : 'ecocycle_gallery_01.jpg',
          capturedAtLabel: 'Just now',
        );

    setState(() {
      _attachedPhoto = attachment;
    });
  }

  void _handleClearPhoto() {
    setState(() {
      _attachedPhoto = null;
    });
  }

  Future<void> _handleCaptureLocation() async {
    if (_isFetchingLocation) return;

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

    if (result.isSuccess) {
      setState(() {
        _isFetchingLocation = false;
        _coordinates = result.coordinates;
        _locationStatus = result.status;
        _locationErrorMessage = null;
      });
      return;
    }

    final message =
        result.message ?? 'Unable to fetch GPS location. Please try again.';
    setState(() {
      _isFetchingLocation = false;
      _locationStatus = result.status;
      _locationErrorMessage = message;
    });

    _showMessage(
      message,
      actionLabel: _settingsLabelForStatus(result.status),
      onAction: _openSettingsForStatus(result.status),
    );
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

  void _handleSubmitReport() {
    final draft = _currentDraft;
    if (!draft.isReadyToSubmit) {
      final missing = <String>[
        if (draft.photo == null) 'a waste photo',
        if (draft.coordinates == null) 'your GPS location',
      ].join(' and ');
      _showMessage('Please attach $missing before submitting.');
      return;
    }

    widget.onSubmitDraft?.call(draft);
    _showDraftSummarySheet(draft);
  }

  void _showDraftSummarySheet(WasteReportDraft draft) {
    showModalBottomSheet<void>(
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
                            'Report Ready for Submission',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'UI draft structured for future backend sync.',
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
                      _SummaryRow(
                        label: 'Category',
                        value: draft.category.label,
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Photo',
                        value: draft.photo?.fileName ?? '-',
                      ),
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Coordinates',
                        value:
                            '${draft.coordinates?.formattedLatitude}, ${draft.coordinates?.formattedLongitude}',
                      ),
                      if (draft.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _SummaryRow(
                          label: 'Notes',
                          value: draft.description.trim(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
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
                                  PhotoEvidenceCard(
                                    photo: _attachedPhoto,
                                    onCaptureCamera: () =>
                                        _handlePickPhoto(PhotoSource.camera),
                                    onUploadGallery: () =>
                                        _handlePickPhoto(PhotoSource.gallery),
                                    onClearPhoto: _handleClearPhoto,
                                  ),
                                  const SizedBox(height: 16),
                                  LocationCaptureCard(
                                    coordinates: _coordinates,
                                    isLoading: _isFetchingLocation,
                                    errorMessage: _locationErrorMessage,
                                    isPermanentlyDenied: _locationStatus ==
                                        LocationStatus.permissionDeniedForever,
                                    onOpenSettings:
                                        _openSettingsForStatus(_locationStatus),
                                    settingsActionLabel:
                                        _settingsLabelForStatus(_locationStatus),
                                    onCaptureLocation: _handleCaptureLocation,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  WasteCategorySelector(
                                    selectedCategory: _selectedCategory,
                                    onCategorySelected: (category) {
                                      setState(() {
                                        _selectedCategory = category;
                                      });
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                  ReportDescriptionCard(
                                    controller: _descriptionController,
                                  ),
                                  const SizedBox(height: 20),
                                  SubmitReportButton(
                                    isReady: draft.isReadyToSubmit,
                                    onPressed: _handleSubmitReport,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            PhotoEvidenceCard(
                              photo: _attachedPhoto,
                              onCaptureCamera: () =>
                                  _handlePickPhoto(PhotoSource.camera),
                              onUploadGallery: () =>
                                  _handlePickPhoto(PhotoSource.gallery),
                              onClearPhoto: _handleClearPhoto,
                            ),
                            const SizedBox(height: 16),
                            WasteCategorySelector(
                              selectedCategory: _selectedCategory,
                              onCategorySelected: (category) {
                                setState(() {
                                  _selectedCategory = category;
                                });
                              },
                            ),
                            const SizedBox(height: 16),
                            LocationCaptureCard(
                              coordinates: _coordinates,
                              isLoading: _isFetchingLocation,
                              errorMessage: _locationErrorMessage,
                              isPermanentlyDenied: _locationStatus ==
                                  LocationStatus.permissionDeniedForever,
                              onOpenSettings:
                                  _openSettingsForStatus(_locationStatus),
                              settingsActionLabel:
                                  _settingsLabelForStatus(_locationStatus),
                              onCaptureLocation: _handleCaptureLocation,
                            ),
                            const SizedBox(height: 16),
                            ReportDescriptionCard(
                              controller: _descriptionController,
                            ),
                            const SizedBox(height: 22),
                            SubmitReportButton(
                              isReady: draft.isReadyToSubmit,
                              onPressed: _handleSubmitReport,
                            ),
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
