import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/report_waste_models.dart';
import '../models/waste_report.dart';
import '../services/location_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../utils/waste_report_styles.dart';
import '../widgets/reports/waste_map_marker.dart';
import '../widgets/reports/waste_report_details_card.dart';
import 'waste_report_details_screen.dart';

/// Interactive OpenStreetMap screen displaying live GPS coordinates and
/// color-coded waste report markers with tap-to-inspect popups.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.isActive = true,
    this.locationService = const GeolocatorLocationService(),
    this.reportService,
    this.tileProvider,
    this.focusedReport,
  });

  /// Controls whether GPS fetching starts automatically when embedded in tabs.
  final bool isActive;
  final LocationService locationService;
  final WasteReportService? reportService;
  final TileProvider? tileProvider;
  final WasteReport? focusedReport;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const LatLng _defaultCenter = LatLng(12.971599, 77.594566);
  static const double _defaultZoom = 14.5;

  final MapController _mapController = MapController();
  late final WasteReportService _reportService;

  GpsCoordinates? _coordinates;
  bool _isFetchingLocation = false;
  bool _hasRequestedInitialLocation = false;
  LocationStatus? _locationStatus;
  String? _locationError;

  List<WasteReport> _reports = const [];
  bool _isLoadingReports = true;
  String? _reportsError;
  WasteCategory? _selectedCategory;
  WasteReport? _selectedReport;
  int _reportsRequestSequence = 0;

  @override
  void initState() {
    super.initState();
    _reportService = widget.reportService ?? SampleWasteReportService();
    _reportService.changes.addListener(_onReportsChanged);
    _selectedReport = widget.focusedReport;
    _loadReports();
    if (widget.isActive) {
      _hasRequestedInitialLocation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _fetchCurrentLocation();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive &&
        !oldWidget.isActive &&
        !_hasRequestedInitialLocation) {
      _hasRequestedInitialLocation = true;
      _fetchCurrentLocation();
    }

    final newFocus = widget.focusedReport;
    if (newFocus != null && newFocus.id != oldWidget.focusedReport?.id) {
      setState(() {
        _selectedCategory = null;
        _selectedReport = newFocus;
      });
      _loadReports(category: null);
      _mapController.move(newFocus.latLng, 16.0);
    }
  }

  @override
  void dispose() {
    _reportService.changes.removeListener(_onReportsChanged);
    _mapController.dispose();
    super.dispose();
  }

  void _onReportsChanged() {
    _loadReports(category: _selectedCategory);
  }

  LatLng? get _currentLatLng {
    final coords = _coordinates;
    if (coords == null) return null;
    return LatLng(coords.latitude, coords.longitude);
  }

  Future<void> _loadReports({WasteCategory? category}) async {
    final requestId = ++_reportsRequestSequence;
    setState(() {
      _isLoadingReports = true;
      _reportsError = null;
    });

    try {
      final fetched = await _reportService.fetchReports(
        categoryFilter: category,
      );
      if (!mounted || requestId != _reportsRequestSequence) return;
      final validReports = fetched
          .where(
            (r) =>
                r.latitude.isFinite &&
                r.longitude.isFinite &&
                r.latitude >= -90 &&
                r.latitude <= 90 &&
                r.longitude >= -180 &&
                r.longitude <= 180,
          )
          .toList(growable: false);
      WasteReport? refreshedSelected;
      if (_selectedReport != null) {
        for (final item in validReports) {
          if (item.id == _selectedReport!.id) {
            refreshedSelected = item;
            break;
          }
        }
      }
      setState(() {
        _reports = validReports;
        _isLoadingReports = false;
        _reportsError = null;
        _selectedReport = refreshedSelected;
      });
    } catch (_) {
      if (!mounted || requestId != _reportsRequestSequence) return;
      setState(() {
        _isLoadingReports = false;
        _reportsError = 'Could not load waste reports. Tap retry.';
      });
    }
  }

  Future<void> _fetchCurrentLocation() async {
    if (_isFetchingLocation) return;

    setState(() {
      _isFetchingLocation = true;
      _locationError = null;
    });

    final result = await widget.locationService.fetchCurrentLocation();
    if (!mounted) return;

    if (result.isSuccess && result.coordinates != null) {
      final coords = result.coordinates!;
      final target = LatLng(coords.latitude, coords.longitude);
      setState(() {
        _isFetchingLocation = false;
        _coordinates = coords;
        _locationStatus = result.status;
        _locationError = null;
      });
      if (_selectedReport == null) {
        _mapController.move(target, 15.5);
      }
      return;
    }

    setState(() {
      _isFetchingLocation = false;
      _locationStatus = result.status;
      _locationError =
          result.message ?? 'Unable to retrieve your current GPS location.';
    });
  }

  void _selectCategory(WasteCategory? category) {
    setState(() {
      _selectedCategory = category;
    });
    _loadReports(category: category);
  }

  void _onSelectReportMarker(WasteReport report) {
    setState(() {
      _selectedReport = report;
    });
    final currentZoom = _mapController.camera.zoom;
    _mapController.move(report.latLng, currentZoom < 15.0 ? 15.5 : currentZoom);
  }

  void _zoomBy(double delta) {
    final camera = _mapController.camera;
    final nextZoom = (camera.zoom + delta).clamp(3.0, 18.0);
    _mapController.move(camera.center, nextZoom);
  }

  void _recenterOnUser() {
    setState(() {
      _selectedReport = null;
    });
    final current = _currentLatLng;
    if (current != null) {
      _mapController.move(current, 16.0);
    }
    _fetchCurrentLocation();
  }

  VoidCallback? _openSettingsCallback() {
    if (_locationStatus == LocationStatus.permissionDeniedForever) {
      return () => widget.locationService.openAppSettings();
    }
    if (_locationStatus == LocationStatus.serviceDisabled) {
      return () => widget.locationService.openLocationSettings();
    }
    return null;
  }

  String _settingsButtonLabel() {
    if (_locationStatus == LocationStatus.serviceDisabled) {
      return 'Location Settings';
    }
    return 'App Settings';
  }

  @override
  Widget build(BuildContext context) {
    final currentLatLng = _currentLatLng;
    final initialCenter =
        widget.focusedReport?.latLng ?? currentLatLng ?? _defaultCenter;

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: _defaultZoom,
            minZoom: 3.0,
            maxZoom: 18.0,
            onTap: (_, _) {
              if (_selectedReport != null) {
                setState(() {
                  _selectedReport = null;
                });
              }
            },
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.ecocycle',
              tileProvider: widget.tileProvider ?? NetworkTileProvider(),
            ),
            if (currentLatLng != null)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: currentLatLng,
                    radius: (_coordinates?.accuracyMeters ?? 35)
                        .clamp(15, 120)
                        .toDouble(),
                    useRadiusInMeter: true,
                    color: AppColors.primaryGreen.withValues(alpha: 0.14),
                    borderColor: AppColors.primaryGreen.withValues(alpha: 0.45),
                    borderStrokeWidth: 1.5,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final report in _reports)
                  Marker(
                    point: report.latLng,
                    width: 48,
                    height: 50,
                    alignment: Alignment.topCenter,
                    child: WasteMapMarker(
                      report: report,
                      isSelected: _selectedReport?.id == report.id,
                      onTap: () => _onSelectReportMarker(report),
                    ),
                  ),
                if (currentLatLng != null)
                  Marker(
                    point: currentLatLng,
                    width: 64,
                    height: 64,
                    alignment: Alignment.center,
                    child: const _CurrentLocationMarker(),
                  ),
              ],
            ),
          ],
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _MapHeaderCard(
                          isLoadingLocation: _isFetchingLocation,
                          hasLocation: currentLatLng != null,
                          hasLocationError: _locationError != null,
                          reportCount: _reports.length,
                          onRefreshTap: () {
                            _fetchCurrentLocation();
                            _loadReports(category: _selectedCategory);
                          },
                        ),
                        const SizedBox(height: 8),
                        _CategoryFilterBar(
                          selectedCategory: _selectedCategory,
                          onSelectCategory: _selectCategory,
                        ),
                        if (_isLoadingReports ||
                            _reportsError != null ||
                            (!_isLoadingReports && _reports.isEmpty)) ...[
                          const SizedBox(height: 8),
                          _ReportsStatusStrip(
                            isLoading: _isLoadingReports,
                            errorMessage: _reportsError,
                            isEmpty: !_isLoadingReports &&
                                _reportsError == null &&
                                _reports.isEmpty,
                            hasActiveFilter: _selectedCategory != null,
                            onRetry: () =>
                                _loadReports(category: _selectedCategory),
                            onResetFilter: () => _selectCategory(null),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                Align(
                  alignment: Alignment.centerRight,
                  child: _MapControlsColumn(
                    isLoading: _isFetchingLocation,
                    onZoomIn: () => _zoomBy(1.0),
                    onZoomOut: () => _zoomBy(-1.0),
                    onRecenter: _recenterOnUser,
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: _selectedReport != null
                        ? ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 330),
                            child: SingleChildScrollView(
                              child: WasteReportDetailsCard(
                                report: _selectedReport!,
                                compact: true,
                                onViewFullDetails: () {
                                  final selected = _selectedReport!;
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (detailsContext) =>
                                          WasteReportDetailsScreen(
                                        report: selected,
                                        reportService: _reportService,
                                        locationService: widget.locationService,
                                        mapTileProvider: widget.tileProvider,
                                        onOpenOnMap: (_) =>
                                            Navigator.of(detailsContext).pop(),
                                      ),
                                    ),
                                  );
                                },
                                onClose: () {
                                  setState(() {
                                    _selectedReport = null;
                                  });
                                },
                              ),
                            ),
                          )
                        : _LocationDetailsCard(
                            coordinates: _coordinates,
                            isLoading: _isFetchingLocation,
                            errorMessage: _locationError,
                            onRetry: _fetchCurrentLocation,
                            onOpenSettings: _openSettingsCallback(),
                            settingsLabel: _settingsButtonLabel(),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.selectedCategory,
    required this.onSelectCategory,
  });

  final WasteCategory? selectedCategory;
  final ValueChanged<WasteCategory?> onSelectCategory;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _FilterChipPill(
            label: 'All',
            color: AppColors.primaryGreen,
            isSelected: selectedCategory == null,
            onTap: () => onSelectCategory(null),
          ),
          for (final category in WasteCategory.values) ...[
            const SizedBox(width: 8),
            _FilterChipPill(
              label: category.label,
              color: WasteReportStyles.categoryColor(category),
              isSelected: selectedCategory == category,
              onTap: () => onSelectCategory(
                selectedCategory == category ? null : category,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected ? color : Colors.white.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(999),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected ? color : AppColors.subtleDivider,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportsStatusStrip extends StatelessWidget {
  const _ReportsStatusStrip({
    required this.isLoading,
    required this.errorMessage,
    required this.isEmpty,
    required this.hasActiveFilter,
    required this.onRetry,
    required this.onResetFilter,
  });

  final bool isLoading;
  final String? errorMessage;
  final bool isEmpty;
  final bool hasActiveFilter;
  final VoidCallback onRetry;
  final VoidCallback onResetFilter;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.subtleDivider),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primaryGreen,
              ),
            ),
            SizedBox(width: 8),
            Text(
              'Loading waste reports...',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    if (errorMessage != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.alertCoralBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 17,
              color: AppColors.alertCoral,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                errorMessage!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.alertCoral,
                ),
              ),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.alertCoral,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Retry',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }

    if (isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.subtleDivider),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 17,
              color: AppColors.textMuted,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'No waste reports found for this view.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (hasActiveFilter)
              TextButton(
                onPressed: onResetFilter,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primaryGreen,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Show All',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _CurrentLocationMarker extends StatelessWidget {
  const _CurrentLocationMarker();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.deepForest,
            borderRadius: BorderRadius.circular(999),
            boxShadow: AppColors.cardShadow,
          ),
          child: const Text(
            'You',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: AppColors.primaryGreen,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3.5),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryGreen.withValues(alpha: 0.4),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MapHeaderCard extends StatelessWidget {
  const _MapHeaderCard({
    required this.isLoadingLocation,
    required this.hasLocation,
    required this.hasLocationError,
    required this.reportCount,
    required this.onRefreshTap,
  });

  final bool isLoadingLocation;
  final bool hasLocation;
  final bool hasLocationError;
  final int reportCount;
  final VoidCallback onRefreshTap;

  @override
  Widget build(BuildContext context) {
    final statusLabel = isLoadingLocation
        ? 'Locating...'
        : hasLocation
            ? 'GPS Locked'
            : hasLocationError
                ? 'GPS Unavailable'
                : 'Map Ready';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: AppColors.cardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.mintSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.softMintBorder),
            ),
            child: const Icon(
              Icons.map_rounded,
              color: AppColors.primaryGreen,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Waste Map',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '$reportCount reports • OpenStreetMap',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: hasLocationError && !isLoadingLocation
                  ? AppColors.warningAmberBg
                  : AppColors.mintSurface,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: hasLocationError && !isLoadingLocation
                    ? AppColors.warningAmber
                    : AppColors.deepForest,
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: isLoadingLocation ? null : onRefreshTap,
            tooltip: 'Refresh GPS location',
            visualDensity: VisualDensity.compact,
            icon: isLoadingLocation
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primaryGreen,
                    ),
                  )
                : const Icon(
                    Icons.refresh_rounded,
                    size: 20,
                    color: AppColors.primaryGreen,
                  ),
          ),
        ],
      ),
    );
  }
}

class _MapControlsColumn extends StatelessWidget {
  const _MapControlsColumn({
    required this.isLoading,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onRecenter,
  });

  final bool isLoading;
  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onRecenter;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.subtleDivider),
            boxShadow: AppColors.cardShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MapControlButton(
                icon: Icons.add_rounded,
                tooltip: 'Zoom in',
                onTap: onZoomIn,
              ),
              const SizedBox(
                width: 28,
                child: Divider(height: 1, color: AppColors.subtleDivider),
              ),
              _MapControlButton(
                icon: Icons.remove_rounded,
                tooltip: 'Zoom out',
                onTap: onZoomOut,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: AppColors.primaryGreen,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppColors.primaryButtonShadow,
          ),
          child: _MapControlButton(
            icon: Icons.my_location_rounded,
            tooltip: 'Center on current location',
            iconColor: Colors.white,
            isLoading: isLoading,
            onTap: isLoading ? null : onRecenter,
          ),
        ),
      ],
    );
  }
}

class _MapControlButton extends StatelessWidget {
  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor = AppColors.textPrimary,
    this.isLoading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color iconColor;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(icon, size: 21, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _LocationDetailsCard extends StatelessWidget {
  const _LocationDetailsCard({
    required this.coordinates,
    required this.isLoading,
    required this.errorMessage,
    required this.onRetry,
    required this.onOpenSettings,
    required this.settingsLabel,
  });

  final GpsCoordinates? coordinates;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback? onOpenSettings;
  final String settingsLabel;

  @override
  Widget build(BuildContext context) {
    final hasCoordinates = coordinates != null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (errorMessage != null && !isLoading) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warningAmberBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_off_rounded,
                    size: 17,
                    color: AppColors.warningAmber,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.warningAmber,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton(
                    onPressed: onOpenSettings ?? onRetry,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.deepForest,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      onOpenSettings != null ? settingsLabel : 'Retry',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Expanded(
                child: _MiniCoordTile(
                  label: 'LATITUDE',
                  value: coordinates?.formattedLatitude ?? '--.------',
                  isActive: hasCoordinates,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniCoordTile(
                  label: 'LONGITUDE',
                  value: coordinates?.formattedLongitude ?? '--.------',
                  isActive: hasCoordinates,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  isLoading
                      ? 'Fetching your current GPS position...'
                      : (coordinates?.areaLabel ??
                          'Tap any waste marker to inspect report details'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                '© OpenStreetMap',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniCoordTile extends StatelessWidget {
  const _MiniCoordTile({
    required this.label,
    required this.value,
    required this.isActive,
  });

  final String label;
  final String value;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isActive ? AppColors.mintSurface : AppColors.scaffoldBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? AppColors.softMintBorder : AppColors.subtleDivider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: isActive ? AppColors.deepForest : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
