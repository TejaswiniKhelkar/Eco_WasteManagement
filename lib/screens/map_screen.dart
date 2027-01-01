import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/map_cluster_models.dart';
import '../models/map_heatmap_models.dart';
import '../models/map_viewport_models.dart';
import '../models/report_waste_models.dart';
import '../models/ward_geospatial_models.dart';
import '../models/waste_report.dart';
import '../services/location_service.dart';
import '../services/local_ward_geospatial_service.dart';
import '../services/map_heatmap_service.dart';
import '../services/map_incident_service.dart';
import '../services/supabase_ward_geospatial_service.dart';
import '../services/supabase_waste_report_service.dart';
import '../services/ward_geospatial_service.dart';
import '../services/waste_report_service.dart';
import '../theme/app_theme.dart';
import '../utils/waste_report_styles.dart';
import '../widgets/map/cluster_incident_list_sheet.dart';
import '../widgets/map/incident_cluster_marker.dart';
import '../widgets/map/map_layer_controls.dart';
import '../widgets/map/map_legend_sheet.dart';
import '../widgets/map/map_status_filter_sheet.dart';
import '../widgets/map/satellite_unavailable_banner.dart';
import '../widgets/reports/waste_map_marker.dart';
import '../widgets/reports/waste_report_details_card.dart';
import 'waste_report_details_screen.dart';

/// Interactive OpenStreetMap & configurable Satellite map screen displaying
/// live GPS coordinates, viewport-fetched canonical incidents, and status filters.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    this.isActive = true,
    this.locationService = const GeolocatorLocationService(),
    this.reportService,
    this.mapIncidentService,
    this.mapHeatmapService,
    this.wardGeospatialService,
    this.tileProvider,
    this.focusedReport,
    this.osmTileUrlTemplate,
    this.osmAttribution,
    this.osmUserAgentPackageName,
    this.satelliteTileUrlTemplate,
    this.satelliteAttribution,
    this.viewportPageLimit = 200,
    this.heatmapCellLimit = 150,
    this.viewportDebounceDuration = const Duration(milliseconds: 350),
    this.initialClusteringEnabled = true,
    this.initialShowWardBoundaries = false,
    this.initialSelectedWardId,
    this.citizenHeatmapMode = false,
    this.clusterRadiusPixels = IncidentClusteringEngine.defaultClusterRadiusPixels,
    this.initialZoom = _defaultZoomValue,
  });

  static const double _defaultZoomValue = 14.5;

  /// Controls whether GPS fetching starts automatically when embedded in tabs.
  final bool isActive;
  /// When true (normal citizen map), individual community incident markers and
  /// clustering are hidden and active garbage density heatmap renders by default.
  final bool citizenHeatmapMode;
  final LocationService locationService;
  final WasteReportService? reportService;
  final MapIncidentService? mapIncidentService;
  final MapHeatmapService? mapHeatmapService;
  final WardGeospatialService? wardGeospatialService;
  final TileProvider? tileProvider;
  final WasteReport? focusedReport;
  final String? osmTileUrlTemplate;
  final String? osmAttribution;
  final String? osmUserAgentPackageName;
  final String? satelliteTileUrlTemplate;
  final String? satelliteAttribution;
  final int viewportPageLimit;
  final int heatmapCellLimit;
  final Duration viewportDebounceDuration;
  final bool initialClusteringEnabled;
  final bool initialShowWardBoundaries;
  final String? initialSelectedWardId;
  final double clusterRadiusPixels;
  final double initialZoom;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const LatLng _defaultCenter = LatLng(12.971599, 77.594566);

  final MapController _mapController = MapController();
  final StreamController<void> _tileResetController =
      StreamController<void>.broadcast();
  late final WasteReportService _reportService;
  late final MapIncidentService _mapIncidentService;
  late final MapHeatmapService _mapHeatmapService;
  late final WardGeospatialService _wardGeospatialService;
  late final TileProvider _tileProvider;
  late final bool _ownsTileProvider;

  Timer? _viewportDebounceTimer;
  MapBoundingBox? _lastFetchedBounds;
  double? _lastHeatmapZoom;
  late double _currentZoom;

  GpsCoordinates? _coordinates;
  bool _isFetchingLocation = false;
  bool _isLiveTrackingActive = false;
  bool _hasRequestedInitialLocation = false;
  bool _userHasInteracted = false;
  LocationStatus? _locationStatus;
  String? _locationError;
  StreamSubscription<LocationFetchResult>? _locationSubscription;
  int _locationRequestSequence = 0;

  List<WasteIncidentMarkerItem> _incidents = const [];
  int _incidentsVersion = 0;
  List<IncidentMapCluster> _clusters = const [];
  ClusterCacheKey? _clusterCacheKey;
  late bool _enableClustering;
  bool _hasMoreIncidents = false;
  int _loadedOffset = 0;
  bool _isLoadingIncidents = true;
  bool _isLoadingMoreIncidents = false;
  String? _incidentsError;

  List<WasteHeatmapCell> _heatmapCells = const [];
  double _heatmapMaxDensity = 0.0;
  int _heatmapTotalActiveIncidents = 0;
  bool _showHeatmap = false;
  bool _isLoadingHeatmap = false;
  String? _heatmapError;
  int _heatmapRequestSequence = 0;

  bool _showWardBoundaries = false;
  bool _isLoadingWards = false;
  String? _wardsError;
  String? _outsideBoundaryNotice;
  List<WardBoundaryRecord> _wardBoundaries = const [];
  WardBoundaryRecord? _selectedWard;
  int _wardRequestSequence = 0;

  WasteCategory? _selectedCategory;
  MapStatusFilter _statusFilter = const MapStatusFilter.all();
  WasteReport? _selectedReport;
  MapBaseLayer _baseLayer = MapBaseLayer.standard;
  bool _hasTileLoadError = false;
  int _failedTileCount = 0;
  String? _tileErrorMessage;
  int _viewportRequestSequence = 0;

  @override
  void initState() {
    super.initState();
    _currentZoom = widget.initialZoom;
    _enableClustering =
        widget.citizenHeatmapMode ? false : widget.initialClusteringEnabled;
    _showWardBoundaries = widget.initialShowWardBoundaries;
    _showHeatmap = widget.citizenHeatmapMode;
    _reportService = widget.reportService ?? SampleWasteReportService();
    final canUseSupabaseServices = SupabaseConfig.isConfigured &&
        (widget.reportService == null ||
            widget.reportService is SupabaseWasteReportService);
    _mapIncidentService = widget.mapIncidentService ??
        (canUseSupabaseServices
            ? SupabaseMapIncidentService(client: Supabase.instance.client)
            : LocalMapIncidentService(reportService: _reportService));
    _mapHeatmapService = widget.mapHeatmapService ??
        (canUseSupabaseServices
            ? SupabaseMapHeatmapService(client: Supabase.instance.client)
            : (widget.citizenHeatmapMode && widget.reportService == null
                ? const UnconfiguredMapHeatmapService()
                : LocalMapHeatmapService(reportService: _reportService)));
    _wardGeospatialService = widget.wardGeospatialService ??
        (canUseSupabaseServices
            ? SupabaseWardGeospatialService(client: Supabase.instance.client)
            : LocalWardGeospatialService(reportService: _reportService));
    _ownsTileProvider = widget.tileProvider == null;
    _tileProvider = widget.tileProvider ?? NetworkTileProvider();
    _reportService.changes.addListener(_onReportsChanged);
    _selectedReport = widget.focusedReport;
    if (!widget.citizenHeatmapMode) {
      _loadViewportIncidents();
    } else {
      _isLoadingIncidents = false;
    }
    if (_showHeatmap) {
      _loadHeatmapCells();
    }
    if (_showWardBoundaries) {
      _loadWardBoundaries();
    }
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
    if (oldWidget.isActive && !widget.isActive) {
      _locationRequestSequence++;
      _stopLocationStream();
      if (_isFetchingLocation) {
        setState(() {
          _isFetchingLocation = false;
        });
      }
    } else if (widget.isActive && !oldWidget.isActive) {
      if (!_hasRequestedInitialLocation) {
        _hasRequestedInitialLocation = true;
        _fetchCurrentLocation();
      } else if (_coordinates != null && _locationSubscription == null) {
        _startLocationStreamIfSupported();
      }
    }

    final newFocus = widget.focusedReport;
    if (newFocus != null && newFocus.id != oldWidget.focusedReport?.id) {
      setState(() {
        _selectedCategory = null;
        _statusFilter = const MapStatusFilter.all();
        _selectedReport = newFocus;
        _userHasInteracted = false;
        _currentZoom = 16.0;
      });
      _mapController.move(newFocus.latLng, 16.0);
      _loadViewportIncidents();
      if (_showHeatmap) {
        _loadHeatmapCells();
      }
    }
  }

  @override
  void dispose() {
    _locationRequestSequence++;
    _stopLocationStream();
    _viewportDebounceTimer?.cancel();
    _reportService.changes.removeListener(_onReportsChanged);
    _tileResetController.close();
    _mapController.dispose();
    if (_ownsTileProvider) {
      _tileProvider.dispose();
    }
    super.dispose();
  }

  void _onReportsChanged() {
    if (!widget.citizenHeatmapMode) {
      _loadViewportIncidents();
    }
    if (_showHeatmap) {
      _loadHeatmapCells();
    }
    if (_showWardBoundaries) {
      _loadWardBoundaries();
    }
  }

  LatLng? get _currentLatLng {
    final coords = _coordinates;
    if (coords == null) return null;
    return LatLng(coords.latitude, coords.longitude);
  }

  String get _effectiveOsmUrl {
    final override = widget.osmTileUrlTemplate?.trim();
    if (override != null && override.isNotEmpty) return override;
    return SupabaseConfig.resolvedOsmTileUrl;
  }

  String get _effectiveOsmAttribution {
    final override = widget.osmAttribution?.trim();
    if (override != null && override.isNotEmpty) return override;
    return SupabaseConfig.resolvedOsmAttribution;
  }

  String get _effectiveUserAgent {
    final override = widget.osmUserAgentPackageName?.trim();
    if (override != null && override.isNotEmpty) return override;
    return SupabaseConfig.resolvedOsmUserAgent;
  }

  bool get _hasValidOsmUrl =>
      SupabaseConfig.isValidTileTemplate(_effectiveOsmUrl);

  String get _effectiveSatelliteUrl =>
      (widget.satelliteTileUrlTemplate ??
              SupabaseConfig.satelliteTileUrlTemplate)
          .trim();

  String get _effectiveSatelliteAttribution =>
      (widget.satelliteAttribution ?? SupabaseConfig.satelliteAttribution)
          .trim();

  bool get _hasConfiguredSatellite =>
      SupabaseConfig.isValidTileTemplate(_effectiveSatelliteUrl);

  MapBoundingBox _currentBoundingBox() {
    try {
      final bounds = _mapController.camera.visibleBounds;
      final candidate = MapBoundingBox(
        minLat: bounds.southWest.latitude,
        minLon: bounds.southWest.longitude,
        maxLat: bounds.northEast.latitude,
        maxLon: bounds.northEast.longitude,
      );
      if (candidate.isValid) {
        return candidate;
      }
    } catch (_) {
      // Camera may not yet be attached on initial build; fall back to bounded box.
    }

    final center =
        _selectedReport?.latLng ??
        _currentLatLng ??
        widget.focusedReport?.latLng ??
        _defaultCenter;
    const halfSpan = 0.035;
    return MapBoundingBox(
      minLat: (center.latitude - halfSpan).clamp(-89.9, 89.9).toDouble(),
      minLon: (center.longitude - halfSpan).clamp(-179.9, 179.9).toDouble(),
      maxLat: (center.latitude + halfSpan).clamp(-89.9, 89.9).toDouble(),
      maxLon: (center.longitude + halfSpan).clamp(-179.9, 179.9).toDouble(),
    );
  }

  void _scheduleViewportRefresh() {
    final nextBounds = _currentBoundingBox();
    final boundsMoved = nextBounds.hasMeaningfulShiftFrom(_lastFetchedBounds);
    final zoomChangedForHeatmap = _showHeatmap &&
        (_lastHeatmapZoom == null ||
            (_currentZoom - _lastHeatmapZoom!).abs() >= 1.0);
    if (!boundsMoved && !zoomChangedForHeatmap) {
      return;
    }

    _viewportDebounceTimer?.cancel();
    _viewportDebounceTimer = Timer(widget.viewportDebounceDuration, () {
      if (!mounted) return;
      final settledBounds = _currentBoundingBox();
      if (!widget.citizenHeatmapMode && boundsMoved) {
        _loadViewportIncidents(boundsOverride: settledBounds);
      }
      if (_showHeatmap && (boundsMoved || zoomChangedForHeatmap)) {
        _loadHeatmapCells(boundsOverride: settledBounds);
      }
      if (_showWardBoundaries && boundsMoved) {
        _loadWardBoundaries();
      }
    });
  }

  void _rebuildClustersIfNeeded() {
    final nextKey = ClusterCacheKey(
      incidentsIdentityHash: _incidentsVersion,
      zoomBucket: IncidentClusteringEngine.zoomBucketFor(_currentZoom),
      enabled: _enableClustering,
      radiusPixels: widget.clusterRadiusPixels,
    );
    if (_clusterCacheKey == nextKey) {
      return;
    }
    _clusterCacheKey = nextKey;
    _clusters = IncidentClusteringEngine.cluster(
      _incidents,
      zoom: _currentZoom,
      enabled: _enableClustering,
      clusterRadiusPixels: widget.clusterRadiusPixels,
    );
  }

  Future<void> _loadViewportIncidents({
    MapBoundingBox? boundsOverride,
    bool loadNextPage = false,
  }) async {
    _viewportDebounceTimer?.cancel();
    final requestId = ++_viewportRequestSequence;
    final targetBounds = boundsOverride ?? _currentBoundingBox();
    _lastFetchedBounds = targetBounds;
    final nextOffset = loadNextPage ? _loadedOffset + widget.viewportPageLimit : 0;

    setState(() {
      if (loadNextPage) {
        _isLoadingMoreIncidents = true;
      } else {
        _isLoadingIncidents = true;
      }
      _incidentsError = null;
    });

    try {
      final result = await _mapIncidentService.fetchViewportIncidents(
        bounds: targetBounds,
        category: _selectedCategory,
        statusFilter: _statusFilter,
        limit: widget.viewportPageLimit,
        offset: nextOffset,
      );

      if (!mounted || requestId != _viewportRequestSequence) return;

      final validPage = result.incidents
          .where((item) => item.id.isNotEmpty && item.hasValidCoordinates)
          .toList(growable: false);

      final combined = loadNextPage
          ? _mergeUniqueById(_incidents, validPage)
          : validPage;

      WasteReport? refreshedSelected;
      if (_selectedReport != null) {
        for (final item in combined) {
          if (item.id == _selectedReport!.id ||
              item.id == _selectedReport!.incidentId ||
              item.linkedReport?.id == _selectedReport!.id) {
            refreshedSelected = item.toDetailsReport();
            break;
          }
        }
      }

      setState(() {
        _lastFetchedBounds = targetBounds;
        _incidents = combined;
        _incidentsVersion++;
        _hasMoreIncidents = result.hasMore;
        _loadedOffset = nextOffset;
        _isLoadingIncidents = false;
        _isLoadingMoreIncidents = false;
        _incidentsError = null;
        _selectedReport = refreshedSelected;
        _rebuildClustersIfNeeded();
      });
    } catch (_) {
      if (!mounted || requestId != _viewportRequestSequence) return;
      setState(() {
        _isLoadingIncidents = false;
        _isLoadingMoreIncidents = false;
        _incidentsError = 'Could not load waste reports. Tap retry.';
      });
    }
  }

  Future<void> _loadHeatmapCells({MapBoundingBox? boundsOverride}) async {
    if (!_showHeatmap) return;

    final requestId = ++_heatmapRequestSequence;
    final targetBounds = boundsOverride ?? _currentBoundingBox();
    final targetZoom = _currentZoom;

    setState(() {
      _isLoadingHeatmap = true;
      _heatmapError = null;
    });

    try {
      final result = await _mapHeatmapService.fetchHeatmapCells(
        bounds: targetBounds,
        zoom: targetZoom,
        category: _selectedCategory,
        limit: widget.heatmapCellLimit,
      );

      if (!mounted ||
          !_showHeatmap ||
          requestId != _heatmapRequestSequence) {
        return;
      }

      final validCells = result.cells
          .where((cell) => cell.isValid)
          .toList(growable: false);

      setState(() {
        _lastHeatmapZoom = targetZoom;
        _heatmapCells = validCells;
        _heatmapMaxDensity = result.maxCellDensity;
        _heatmapTotalActiveIncidents = result.totalActiveIncidents;
        _isLoadingHeatmap = false;
        _heatmapError = null;
      });
    } on MapHeatmapUnavailableException catch (error) {
      if (!mounted ||
          !_showHeatmap ||
          requestId != _heatmapRequestSequence) {
        return;
      }
      setState(() {
        _heatmapCells = const [];
        _heatmapMaxDensity = 0.0;
        _heatmapTotalActiveIncidents = 0;
        _isLoadingHeatmap = false;
        _heatmapError = error.message;
      });
    } on StateError catch (error) {
      if (!mounted ||
          !_showHeatmap ||
          requestId != _heatmapRequestSequence) {
        return;
      }
      setState(() {
        _heatmapCells = const [];
        _heatmapMaxDensity = 0.0;
        _heatmapTotalActiveIncidents = 0;
        _isLoadingHeatmap = false;
        _heatmapError = error.message;
      });
    } catch (_) {
      if (!mounted ||
          !_showHeatmap ||
          requestId != _heatmapRequestSequence) {
        return;
      }
      setState(() {
        _isLoadingHeatmap = false;
        _heatmapError = 'Could not load active waste heatmap. Tap retry.';
      });
    }
  }

  List<WasteIncidentMarkerItem> _mergeUniqueById(
    List<WasteIncidentMarkerItem> existing,
    List<WasteIncidentMarkerItem> nextPage,
  ) {
    final seen = <String>{for (final item in existing) item.id};
    final merged = List<WasteIncidentMarkerItem>.from(existing);
    for (final item in nextPage) {
      if (seen.add(item.id)) {
        merged.add(item);
      }
    }
    return List<WasteIncidentMarkerItem>.unmodifiable(merged);
  }

  void _stopLocationStream() {
    _locationSubscription?.cancel();
    _locationSubscription = null;
    _isLiveTrackingActive = false;
  }

  void _startLocationStreamIfSupported() {
    if (!mounted || !widget.isActive || _locationSubscription != null) return;
    final service = widget.locationService;
    if (service is! LiveLocationService) return;

    _locationSubscription = service.watchLocation().listen(
      (result) {
        if (!mounted || !widget.isActive) return;

        if (result.isSuccess && result.coordinates != null) {
          final previous = _coordinates;
          final next = result.coordinates!;
          final target = LatLng(next.latitude, next.longitude);
          setState(() {
            _coordinates = next;
            _locationStatus = LocationStatus.success;
            _locationError = null;
            _isLiveTrackingActive = true;
          });

          final movedEnough = previous == null ||
              const Distance().as(
                    LengthUnit.Meter,
                    LatLng(previous.latitude, previous.longitude),
                    target,
                  ) >=
                  15.0;
          if (movedEnough && _selectedReport == null && !_userHasInteracted) {
            _mapController.move(target, _currentZoom);
            _scheduleViewportRefresh();
          }
          return;
        }

        final revoked = result.status == LocationStatus.permissionDenied ||
            result.status == LocationStatus.permissionDeniedForever;
        final fatal = revoked || result.status == LocationStatus.serviceDisabled;
        if (fatal) {
          _stopLocationStream();
        }
        setState(() {
          _isLiveTrackingActive = false;
          if (revoked) {
            _coordinates = null;
          }
          _locationStatus = result.status;
          _locationError =
              result.message ?? 'Location updates paused. Tap Retry.';
        });
      },
      onError: (_) {
        if (!mounted) return;
        _stopLocationStream();
        setState(() {
          _isLiveTrackingActive = false;
          _locationStatus = LocationStatus.error;
          _locationError =
              'Location stream encountered an error. Tap Retry to resume.';
        });
      },
      cancelOnError: false,
    );
  }

  Future<void> _fetchCurrentLocation() async {
    if (_isFetchingLocation) return;

    final requestId = ++_locationRequestSequence;
    setState(() {
      _isFetchingLocation = true;
      _locationError = null;
    });

    final result = await widget.locationService.fetchCurrentLocation();
    if (!mounted || requestId != _locationRequestSequence) return;

    if (result.isSuccess && result.coordinates != null) {
      final coords = result.coordinates!;
      final target = LatLng(coords.latitude, coords.longitude);
      setState(() {
        _isFetchingLocation = false;
        _coordinates = coords;
        _locationStatus = result.status;
        _locationError = null;
      });
      if (_selectedReport == null && !_userHasInteracted) {
        final previousCenter = _lastFetchedBounds;
        setState(() {
          _currentZoom = 15.5;
          _rebuildClustersIfNeeded();
        });
        _mapController.move(target, 15.5);
        final movedToNewLocation = previousCenter == null ||
            (target.latitude - previousCenter.centerLat).abs() >=
                (previousCenter.latSpan * 0.12) ||
            (target.longitude - previousCenter.centerLon).abs() >=
                (previousCenter.lonSpan * 0.12);
        if (movedToNewLocation) {
          if (!widget.citizenHeatmapMode) {
            _loadViewportIncidents();
          }
          if (_showHeatmap) {
            _loadHeatmapCells();
          }
          if (_showWardBoundaries) {
            _loadWardBoundaries();
          }
        }
      }
      _startLocationStreamIfSupported();
      return;
    }

    _stopLocationStream();
    final revoked = result.status == LocationStatus.permissionDenied ||
        result.status == LocationStatus.permissionDeniedForever;
    setState(() {
      _isFetchingLocation = false;
      _isLiveTrackingActive = false;
      if (revoked) {
        _coordinates = null;
      }
      _locationStatus = result.status;
      _locationError =
          result.message ?? 'Unable to retrieve your current GPS location.';
    });
  }

  void _handleTileError(TileImage tile, Object error, StackTrace? stackTrace) {
    if (!mounted) return;
    final detail = error.toString().toLowerCase();
    final isRateLimited =
        detail.contains('429') || detail.contains('too many requests');
    final nextMessage = isRateLimited
        ? 'Tile server rate limit reached (HTTP 429). Please pause zooming briefly or retry.'
        : 'Map tiles failed to load. Check your network connection.';
    if (_hasTileLoadError && _tileErrorMessage == nextMessage) {
      _failedTileCount++;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _hasTileLoadError = true;
        _failedTileCount++;
        _tileErrorMessage = nextMessage;
      });
    });
  }

  Widget _buildPolicyTileWidget(
    BuildContext context,
    Widget tileWidget,
    TileImage tile,
  ) {
    if (_hasTileLoadError && tile.loadFinishedAt != null && !tile.loadError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_hasTileLoadError) return;
        setState(() {
          _hasTileLoadError = false;
          _failedTileCount = 0;
          _tileErrorMessage = null;
        });
      });
    }
    return tileWidget;
  }

  void _retryTiles() {
    setState(() {
      _hasTileLoadError = false;
      _failedTileCount = 0;
      _tileErrorMessage = null;
    });
    if (!_tileResetController.isClosed) {
      _tileResetController.add(null);
    }
  }

  void _selectBaseLayer(MapBaseLayer layer) {
    if (_baseLayer == layer && !_hasTileLoadError) return;
    setState(() {
      _baseLayer = layer;
      _hasTileLoadError = false;
      _failedTileCount = 0;
      _tileErrorMessage = null;
    });
  }

  void _selectCategory(WasteCategory? category) {
    setState(() {
      _selectedCategory = category;
    });
    if (!widget.citizenHeatmapMode) {
      _loadViewportIncidents();
    }
    if (_showHeatmap) {
      _loadHeatmapCells();
    }
  }

  void _toggleHeatmap() {
    final nextValue = !_showHeatmap;
    setState(() {
      _showHeatmap = nextValue;
      if (!nextValue) {
        _isLoadingHeatmap = false;
        _heatmapError = null;
      }
    });
    if (nextValue) {
      _loadHeatmapCells();
    }
  }

  void _toggleClustering() {
    setState(() {
      _enableClustering = !_enableClustering;
      _rebuildClustersIfNeeded();
    });
  }

  void _toggleWardBoundaries() {
    final nextValue = !_showWardBoundaries;
    setState(() {
      _showWardBoundaries = nextValue;
      _outsideBoundaryNotice = null;
      if (!nextValue) {
        _isLoadingWards = false;
        _wardsError = null;
        _selectedWard = null;
      }
    });
    if (nextValue) {
      _loadWardBoundaries();
    }
  }

  Future<void> _loadWardBoundaries() async {
    final requestId = ++_wardRequestSequence;
    setState(() {
      _isLoadingWards = true;
      _wardsError = null;
    });

    try {
      final bounds = _currentBoundingBox();
      final fetched = await _wardGeospatialService.fetchWardBoundaries(
        bounds: bounds,
        includeMissingBoundaries: true,
      );
      if (!mounted || requestId != _wardRequestSequence) return;

      WardBoundaryRecord? nextSelected = _selectedWard;
      final targetId = widget.initialSelectedWardId ?? _selectedWard?.wardId;
      if (targetId != null) {
        for (final w in fetched) {
          if (w.wardId == targetId) {
            nextSelected = w;
            break;
          }
        }
      }

      setState(() {
        _wardBoundaries = fetched;
        _selectedWard = nextSelected;
        _isLoadingWards = false;
        _wardsError = null;
      });
    } on WardGeospatialException catch (err) {
      if (!mounted || requestId != _wardRequestSequence) return;
      setState(() {
        _isLoadingWards = false;
        _wardsError = err.message;
      });
    } catch (_) {
      if (!mounted || requestId != _wardRequestSequence) return;
      setState(() {
        _isLoadingWards = false;
        _wardsError = 'Unable to load ward boundaries right now.';
      });
    }
  }

  void _handleWardMapTap(LatLng tapped) {
    if (_selectedReport != null) {
      setState(() => _selectedReport = null);
    }
    if (!_showWardBoundaries) return;

    final detection = WardGeometryEngine.detectBestWard(
      latitude: tapped.latitude,
      longitude: tapped.longitude,
      wards: _wardBoundaries,
    );
    if (detection.isDetected) {
      for (final w in _wardBoundaries) {
        if (w.wardId == detection.wardId) {
          setState(() {
            _selectedWard = w;
            _outsideBoundaryNotice = null;
          });
          return;
        }
      }
    } else if (_wardBoundaries.any((w) => w.hasRenderablePolygons)) {
      setState(() {
        _selectedWard = null;
        _outsideBoundaryNotice =
            'Tapped point (${tapped.latitude.toStringAsFixed(4)}, ${tapped.longitude.toStringAsFixed(4)}) is outside registered ward boundaries.';
      });
    }
  }

  void _onSelectCluster(IncidentMapCluster cluster) {
    _userHasInteracted = true;
    final expansionZoom = IncidentClusteringEngine.nextExpansionZoom(
      cluster: cluster,
      currentZoom: _currentZoom,
      clusterRadiusPixels: widget.clusterRadiusPixels,
    );

    if (expansionZoom != null && expansionZoom > _currentZoom + 0.1) {
      setState(() {
        _currentZoom = expansionZoom;
        _rebuildClustersIfNeeded();
      });
      _mapController.move(cluster.latLng, expansionZoom);
      _scheduleViewportRefresh();
      return;
    }

    // Small cluster or coincident spots that cannot split further: open list.
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => ClusterIncidentListSheet(
        cluster: cluster,
        onZoomIn: _currentZoom < 17.5
            ? () {
                Navigator.of(sheetContext).pop();
                setState(() {
                  _currentZoom = 17.5;
                  _rebuildClustersIfNeeded();
                });
                _mapController.move(cluster.latLng, 17.5);
                _scheduleViewportRefresh();
              }
            : null,
        onSelectIncident: (item) {
          Navigator.of(sheetContext).pop();
          final report = item.toDetailsReport();
          setState(() {
            _selectedReport = report;
          });
          _openReportDetailsScreen(report);
        },
      ),
    );
  }

  void _openReportDetailsScreen(WasteReport selected) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (detailsContext) => WasteReportDetailsScreen(
          report: selected,
          reportService: _reportService,
          locationService: widget.locationService,
          mapTileProvider: _tileProvider,
          onOpenOnMap: (_) => Navigator.of(detailsContext).pop(),
        ),
      ),
    );
  }

  void _openStatusFilterSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => MapStatusFilterSheet(
        currentFilter: _statusFilter,
        onSelectFilter: (nextFilter) {
          Navigator.of(sheetContext).pop();
          setState(() {
            _statusFilter = nextFilter;
          });
          _loadViewportIncidents();
        },
      ),
    );
  }

  void _onSelectIncidentMarker(WasteIncidentMarkerItem incident) {
    _userHasInteracted = true;
    final detailsReport = incident.toDetailsReport();
    setState(() {
      _selectedReport = detailsReport;
    });
    final currentZoom = _mapController.camera.zoom;
    _mapController.move(incident.latLng, currentZoom < 15.0 ? 15.5 : currentZoom);
  }

  void _openLegendSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const MapLegendSheet(),
    );
  }

  void _openAttributionDialog(String attributionText, String tileUrlText) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Map Data & Attribution'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              attributionText,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.deepForest,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'OpenStreetMap map data is open data licensed under the Open Data Commons Open Database License (ODbL) by the OpenStreetMap Foundation (openstreetmap.org/copyright).',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 8),
            Text(
              'Tile provider: $tileUrlText\nPolicy: Viewport-bounded loading with maxNativeZoom 19 and tap-ignore caching.',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _zoomBy(double delta) {
    _userHasInteracted = true;
    final camera = _mapController.camera;
    final nextZoom = (camera.zoom + delta).clamp(3.0, 19.0);
    setState(() {
      _currentZoom = nextZoom;
      _rebuildClustersIfNeeded();
    });
    _mapController.move(camera.center, nextZoom);
    _scheduleViewportRefresh();
  }

  void _recenterOnUser() {
    _userHasInteracted = false;
    setState(() {
      _selectedReport = null;
    });
    final current = _currentLatLng;
    if (current != null) {
      setState(() {
        _currentZoom = 16.0;
        _rebuildClustersIfNeeded();
      });
      _mapController.move(current, 16.0);
      _scheduleViewportRefresh();
    }
    _fetchCurrentLocation();
  }

  bool get _canOpenPlatformSettings {
    final service = widget.locationService;
    if (service is LiveLocationService) {
      return service.canOpenPlatformSettings;
    }
    return !kIsWeb;
  }

  VoidCallback? _openSettingsCallback() {
    if (!_canOpenPlatformSettings) return null;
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
    final isSatelliteSelected = _baseLayer == MapBaseLayer.satellite;
    final showSatelliteUnavailable =
        isSatelliteSelected && !_hasConfiguredSatellite;
    final attributionText = isSatelliteSelected
        ? (_hasConfiguredSatellite
            ? (_effectiveSatelliteAttribution.isNotEmpty
                ? _effectiveSatelliteAttribution
                : 'Satellite imagery')
            : 'Satellite unavailable')
        : _effectiveOsmAttribution;
    final activeTileUrl =
        isSatelliteSelected ? _effectiveSatelliteUrl : _effectiveOsmUrl;
    final invalidOsmConfig = !isSatelliteSelected && !_hasValidOsmUrl;

    return Stack(
      children: [
        ColoredBox(
          color: AppColors.scaffoldBackground,
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              backgroundColor: AppColors.scaffoldBackground,
              initialCenter: initialCenter,
              initialZoom: _currentZoom,
              minZoom: 3.0,
              maxZoom: 19.0,
              onMapEvent: (event) {
                if (event is MapEventMoveStart &&
                    event.source != MapEventSource.mapController) {
                  _userHasInteracted = true;
                } else if (event is MapEventMoveEnd ||
                    event is MapEventFlingAnimationEnd ||
                    event is MapEventDoubleTapZoomEnd ||
                    event is MapEventScrollWheelZoom) {
                  final nextZoom = event.camera.zoom;
                  final prevBucket =
                      IncidentClusteringEngine.zoomBucketFor(_currentZoom);
                  final nextBucket =
                      IncidentClusteringEngine.zoomBucketFor(nextZoom);
                  _currentZoom = nextZoom;
                  if (prevBucket != nextBucket && _enableClustering) {
                    setState(() {
                      _rebuildClustersIfNeeded();
                    });
                  }
                  _scheduleViewportRefresh();
                }
              },
              onTap: (_, point) => _handleWardMapTap(point),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all,
              ),
            ),
            children: [
              if (_baseLayer == MapBaseLayer.standard && _hasValidOsmUrl)
                TileLayer(
                  urlTemplate: _effectiveOsmUrl,
                  subdomains: _effectiveOsmUrl.contains('{s}')
                      ? const ['a', 'b', 'c']
                      : const [],
                  userAgentPackageName: _effectiveUserAgent,
                  tileProvider: _tileProvider,
                  minZoom: 3.0,
                  maxZoom: 19.0,
                  minNativeZoom: 0,
                  maxNativeZoom: SupabaseConfig.osmMaxNativeZoom,
                  keepBuffer: 2,
                  panBuffer: 1,
                  reset: _tileResetController.stream,
                  tileUpdateTransformer: TileUpdateTransformers.ignoreTapEvents,
                  tileDisplay: const TileDisplay.fadeIn(),
                  evictErrorTileStrategy:
                      EvictErrorTileStrategy.notVisibleRespectMargin,
                  tileBuilder: _buildPolicyTileWidget,
                  errorTileCallback: _handleTileError,
                )
              else if (isSatelliteSelected && _hasConfiguredSatellite)
                TileLayer(
                  urlTemplate: _effectiveSatelliteUrl,
                  subdomains: _effectiveSatelliteUrl.contains('{s}')
                      ? const ['a', 'b', 'c']
                      : const [],
                  userAgentPackageName: _effectiveUserAgent,
                  tileProvider: _tileProvider,
                  minZoom: 3.0,
                  maxZoom: 19.0,
                  keepBuffer: 2,
                  panBuffer: 1,
                  reset: _tileResetController.stream,
                  tileUpdateTransformer: TileUpdateTransformers.ignoreTapEvents,
                  tileDisplay: const TileDisplay.fadeIn(),
                  evictErrorTileStrategy:
                      EvictErrorTileStrategy.notVisibleRespectMargin,
                  tileBuilder: _buildPolicyTileWidget,
                  errorTileCallback: _handleTileError,
                ),
              if (_showWardBoundaries)
                PolygonLayer(
                  polygons: [
                    for (final ward in _wardBoundaries)
                      if (ward.hasRenderablePolygons)
                        for (final poly in ward.polygons)
                          Polygon(
                            points: poly.outerRing,
                            holePointsList: poly.holes,
                            color: _selectedWard?.wardId == ward.wardId
                                ? AppColors.primaryGreen.withValues(alpha: 0.24)
                                : AppColors.emeraldGlow.withValues(alpha: 0.11),
                            borderColor: _selectedWard?.wardId == ward.wardId
                                ? AppColors.deepForest
                                : AppColors.primaryGreen,
                            borderStrokeWidth:
                                _selectedWard?.wardId == ward.wardId ? 2.6 : 1.6,
                          ),
                  ],
                ),
              if (_showHeatmap && _heatmapCells.isNotEmpty)
                CircleLayer(
                  circles: [
                    for (final cell in _heatmapCells) ...[
                      CircleMarker(
                        point: cell.latLng,
                        radius:
                            (cell.radiusMeters * 1.45).clamp(160.0, 4400.0),
                        useRadiusInMeter: true,
                        color: HeatmapVisualScale.colorForCell(
                          cell,
                          maxDensity: _heatmapMaxDensity,
                        ).withValues(
                          alpha: HeatmapVisualScale.haloOpacityForCell(
                            cell,
                            maxDensity: _heatmapMaxDensity,
                          ),
                        ),
                        borderColor: Colors.transparent,
                        borderStrokeWidth: 0,
                      ),
                      CircleMarker(
                        point: cell.latLng,
                        radius: cell.radiusMeters.clamp(120.0, 3200.0),
                        useRadiusInMeter: true,
                        color: HeatmapVisualScale.colorForCell(
                          cell,
                          maxDensity: _heatmapMaxDensity,
                        ).withValues(
                          alpha: HeatmapVisualScale.fillOpacityForCell(
                            cell,
                            maxDensity: _heatmapMaxDensity,
                          ),
                        ),
                        borderColor: HeatmapVisualScale.colorForCell(
                          cell,
                          maxDensity: _heatmapMaxDensity,
                        ).withValues(alpha: 0.42),
                        borderStrokeWidth: 1.0,
                      ),
                    ],
                  ],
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
                      borderColor:
                          AppColors.primaryGreen.withValues(alpha: 0.45),
                      borderStrokeWidth: 1.5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (_showWardBoundaries && _currentZoom >= 11.5)
                    for (final ward in _wardBoundaries)
                      if (ward.displayLabelPosition != null)
                        Marker(
                          point: ward.displayLabelPosition!,
                          width: 136,
                          height: 28,
                          alignment: Alignment.center,
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _selectedWard = ward;
                              _selectedReport = null;
                              _outsideBoundaryNotice = null;
                            }),
                            child: Container(
                              key: ValueKey('ward_map_label_${ward.wardId}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: _selectedWard?.wardId == ward.wardId
                                    ? AppColors.deepForest
                                    : Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(AppRadii.pill),
                                border: Border.all(
                                  color: AppColors.primaryGreen,
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                ward.wardName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: _selectedWard?.wardId == ward.wardId
                                      ? Colors.white
                                      : AppColors.deepForest,
                                ),
                              ),
                            ),
                          ),
                        ),
                  if (!widget.citizenHeatmapMode)
                    for (final cluster in _clusters)
                      if (cluster.isCluster)
                        Marker(
                          point: cluster.latLng,
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          child: IncidentClusterMarker(
                            cluster: cluster,
                            onTap: () => _onSelectCluster(cluster),
                          ),
                        )
                      else
                        Marker(
                          point: cluster.singleIncident.latLng,
                          width: 52,
                          height: 52,
                          alignment: Alignment.topCenter,
                          child: WasteMapMarker(
                            report: cluster.singleIncident.toDetailsReport(),
                            reportCount: cluster.singleIncident.reportCount,
                            isSelected: _selectedReport?.id ==
                                    cluster.singleIncident.id ||
                                _selectedReport?.incidentId ==
                                    cluster.singleIncident.id ||
                                (cluster.singleIncident.linkedReport != null &&
                                    _selectedReport?.id ==
                                        cluster
                                            .singleIncident.linkedReport!.id),
                            onTap: () =>
                                _onSelectIncidentMarker(cluster.singleIncident),
                          ),
                        )
                  else if (widget.focusedReport != null)
                    Marker(
                      point: widget.focusedReport!.latLng,
                      width: 52,
                      height: 52,
                      alignment: Alignment.topCenter,
                      child: WasteMapMarker(
                        report: widget.focusedReport!,
                        isSelected: _selectedReport?.id ==
                            widget.focusedReport!.id,
                        onTap: () => setState(() {
                          _selectedReport = widget.focusedReport;
                        }),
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
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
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
                          reportCount: widget.citizenHeatmapMode
                              ? _heatmapTotalActiveIncidents
                              : _incidents.length,
                          subtitleOverride: widget.citizenHeatmapMode
                              ? '$_heatmapTotalActiveIncidents active hotspots • ${isSatelliteSelected ? 'Satellite' : 'OpenStreetMap'}'
                              : null,
                          baseLayerLabel: isSatelliteSelected
                              ? 'Satellite'
                              : 'OpenStreetMap',
                          onRefreshTap: () {
                            _userHasInteracted = false;
                            _fetchCurrentLocation();
                            if (!widget.citizenHeatmapMode) {
                              _loadViewportIncidents();
                            }
                            if (_showHeatmap) {
                              _loadHeatmapCells();
                            }
                            if (_showWardBoundaries) {
                              _loadWardBoundaries();
                            }
                          },
                        ),
                        const SizedBox(height: 8),
                        MapLayerControls(
                          baseLayer: _baseLayer,
                          statusFilter: _statusFilter,
                          enableClustering: _enableClustering,
                          showHeatmap: _showHeatmap,
                          showWardBoundaries: _showWardBoundaries,
                          onSelectBaseLayer: _selectBaseLayer,
                          onToggleClustering: widget.citizenHeatmapMode
                              ? null
                              : _toggleClustering,
                          onToggleHeatmap: _toggleHeatmap,
                          onToggleWardBoundaries: _toggleWardBoundaries,
                          onOpenStatusFilter: widget.citizenHeatmapMode
                              ? null
                              : _openStatusFilterSheet,
                          onOpenLegend: _openLegendSheet,
                        ),
                        const SizedBox(height: 8),
                        _CategoryFilterBar(
                          selectedCategory: _selectedCategory,
                          onSelectCategory: _selectCategory,
                        ),
                        if (showSatelliteUnavailable) ...[
                          const SizedBox(height: 8),
                          SatelliteUnavailableBanner(
                            onSwitchToStandard: () =>
                                _selectBaseLayer(MapBaseLayer.standard),
                          ),
                        ],
                        if (invalidOsmConfig) ...[
                          const SizedBox(height: 8),
                          const _TileErrorBanner(
                            message:
                                'Invalid OpenStreetMap tile URL template configuration.',
                          ),
                        ] else if (_hasTileLoadError &&
                            !showSatelliteUnavailable) ...[
                          const SizedBox(height: 8),
                          _TileErrorBanner(
                            message: _tileErrorMessage ??
                                'Map tiles failed to load. Check your network connection.',
                            failedCount: _failedTileCount,
                            onRetry: _retryTiles,
                          ),
                        ],
                        if (!widget.citizenHeatmapMode &&
                            (_isLoadingIncidents ||
                                _incidentsError != null ||
                                (!_isLoadingIncidents && _incidents.isEmpty) ||
                                _hasMoreIncidents)) ...[
                          const SizedBox(height: 8),
                          _ReportsStatusStrip(
                            isLoading: _isLoadingIncidents,
                            errorMessage: _incidentsError,
                            isEmpty: !_isLoadingIncidents &&
                                _incidentsError == null &&
                                _incidents.isEmpty,
                            hasMore: _hasMoreIncidents && _incidentsError == null,
                            isLoadingMore: _isLoadingMoreIncidents,
                            loadedCount: _incidents.length,
                            hasActiveFilter: _selectedCategory != null ||
                                !_statusFilter.isDefault,
                            onRetry: () => _loadViewportIncidents(),
                            onLoadMore: () =>
                                _loadViewportIncidents(loadNextPage: true),
                            onResetFilter: () {
                              setState(() {
                                _selectedCategory = null;
                                _statusFilter = const MapStatusFilter.all();
                              });
                              _loadViewportIncidents();
                              if (_showHeatmap) {
                                _loadHeatmapCells();
                              }
                            },
                          ),
                        ],
                        if (_showHeatmap &&
                            (_isLoadingHeatmap ||
                                _heatmapError != null ||
                                (!_isLoadingHeatmap &&
                                    _heatmapCells.isEmpty))) ...[
                          const SizedBox(height: 6),
                          _HeatmapStatusStrip(
                            isLoading: _isLoadingHeatmap,
                            errorMessage: _heatmapError,
                            isEmpty: !_isLoadingHeatmap &&
                                _heatmapError == null &&
                                _heatmapCells.isEmpty,
                            onRetry: () => _loadHeatmapCells(),
                          ),
                        ],
                        if (_showWardBoundaries &&
                            (_isLoadingWards ||
                                _wardsError != null ||
                                _outsideBoundaryNotice != null ||
                                (!_isLoadingWards &&
                                    _wardsError == null &&
                                    _wardBoundaries.every(
                                      (w) => !w.hasRenderablePolygons,
                                    )))) ...[
                          const SizedBox(height: 6),
                          _WardLayerStatusStrip(
                            isLoading: _isLoadingWards,
                            errorMessage: _wardsError,
                            outsideNotice: _outsideBoundaryNotice,
                            missingPolygonCount: _wardBoundaries
                                .where((w) => !w.hasRenderablePolygons)
                                .length,
                            hasAnyPolygons: _wardBoundaries
                                .any((w) => w.hasRenderablePolygons),
                            onRetry: _loadWardBoundaries,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _MapAttributionChip(
                      label: attributionText,
                      onTap: () => _openAttributionDialog(
                        attributionText,
                        activeTileUrl.isEmpty ? 'Unavailable' : activeTileUrl,
                      ),
                    ),
                    const Spacer(),
                    _MapControlsColumn(
                      isLoading: _isFetchingLocation,
                      onZoomIn: () => _zoomBy(1.0),
                      onZoomOut: () => _zoomBy(-1.0),
                      onRecenter: _recenterOnUser,
                    ),
                  ],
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
                                onViewFullDetails: () =>
                                    _openReportDetailsScreen(_selectedReport!),
                                onClose: () {
                                  setState(() {
                                    _selectedReport = null;
                                  });
                                },
                              ),
                            ),
                          )
                        : _selectedWard != null
                            ? _SelectedWardSummaryCard(
                                ward: _selectedWard!,
                                onClose: () =>
                                    setState(() => _selectedWard = null),
                              )
                            : _LocationDetailsCard(
                                coordinates: _coordinates,
                                isLoading: _isFetchingLocation,
                                isLiveTrackingActive: _isLiveTrackingActive,
                                errorMessage: _locationError,
                                emptyHintText: widget.citizenHeatmapMode
                                    ? 'Pan or zoom to inspect local garbage density'
                                    : null,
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

class _TileErrorBanner extends StatelessWidget {
  const _TileErrorBanner({
    this.message = 'Map tiles failed to load. Check your network connection.',
    this.failedCount = 0,
    this.onRetry,
  });

  final String message;
  final int failedCount;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('map_tile_error_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.alertCoralBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 16,
            color: AppColors.alertCoral,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.alertCoral,
              ),
            ),
          ),
          if (onRetry != null)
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
}

class _MapAttributionChip extends StatelessWidget {
  const _MapAttributionChip({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(AppRadii.pill),
      child: InkWell(
        key: const ValueKey('map_attribution_chip'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 230),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(color: AppColors.subtleDivider),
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
              const Icon(
                Icons.info_outline_rounded,
                size: 13,
                color: AppColors.deepForest,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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
    required this.hasMore,
    required this.isLoadingMore,
    required this.loadedCount,
    required this.hasActiveFilter,
    required this.onRetry,
    required this.onLoadMore,
    required this.onResetFilter,
  });

  final bool isLoading;
  final String? errorMessage;
  final bool isEmpty;
  final bool hasMore;
  final bool isLoadingMore;
  final int loadedCount;
  final bool hasActiveFilter;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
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

    if (hasMore) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.subtleDivider),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Showing $loadedCount in view',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: isLoadingMore ? null : onLoadMore,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryGreen,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                isLoadingMore ? 'Loading...' : 'Load More',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _WardLayerStatusStrip extends StatelessWidget {
  const _WardLayerStatusStrip({
    required this.isLoading,
    required this.hasAnyPolygons,
    required this.missingPolygonCount,
    required this.onRetry,
    this.errorMessage,
    this.outsideNotice,
  });

  final bool isLoading;
  final String? errorMessage;
  final String? outsideNotice;
  final int missingPolygonCount;
  final bool hasAnyPolygons;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final String text;
    if (isLoading) {
      text = 'Loading registered ward boundaries...';
    } else if (errorMessage != null) {
      text = errorMessage!;
    } else if (outsideNotice != null) {
      text = outsideNotice!;
    } else if (!hasAnyPolygons) {
      text = missingPolygonCount > 0
          ? '$missingPolygonCount registered wards lack polygons (municipality dataset pending).'
          : 'No municipal ward boundaries configured for this area.';
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      key: const ValueKey('ward_layer_status_strip'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.softMintBorder),
      ),
      child: Row(
        children: [
          Icon(
            errorMessage != null
                ? Icons.error_outline_rounded
                : Icons.pentagon_outlined,
            size: 15,
            color: errorMessage != null
                ? AppColors.alertCoral
                : AppColors.deepForest,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          if (errorMessage != null)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}

class _SelectedWardSummaryCard extends StatelessWidget {
  const _SelectedWardSummaryCard({
    required this.ward,
    required this.onClose,
  });

  final WardBoundaryRecord ward;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('selected_ward_card_${ward.wardId}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.softMintBorder),
        boxShadow: AppShadows.layeredCard,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ward.wardName,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.deepForest,
                      ),
                    ),
                    if (ward.hierarchySubtitle != null)
                      Text(
                        ward.hierarchySubtitle!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 20),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                'Level: ${ward.level.label}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'Canonical Incidents: ${ward.totalIncidents}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'Active: ${ward.activeIncidents}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.warningAmber,
                ),
              ),
              Text(
                'Verified Resolved: ${ward.verifiedResolvedIncidents}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryGreen,
                ),
              ),
            ],
          ),
        ],
      ),
    );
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
    required this.baseLayerLabel,
    required this.onRefreshTap,
    this.subtitleOverride,
  });

  final bool isLoadingLocation;
  final bool hasLocation;
  final bool hasLocationError;
  final int reportCount;
  final String baseLayerLabel;
  final VoidCallback onRefreshTap;
  final String? subtitleOverride;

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
                  subtitleOverride ?? '$reportCount reports • $baseLayerLabel',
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
          child: Semantics(
            label: 'My Location',
            button: true,
            child: _MapControlButton(
              icon: Icons.my_location_rounded,
              tooltip: 'Center on current location',
              iconColor: Colors.white,
              isLoading: isLoading,
              onTap: isLoading ? null : onRecenter,
            ),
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
    required this.isLiveTrackingActive,
    required this.errorMessage,
    required this.onRetry,
    required this.onOpenSettings,
    required this.settingsLabel,
    this.emptyHintText,
  });

  final GpsCoordinates? coordinates;
  final bool isLoading;
  final bool isLiveTrackingActive;
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback? onOpenSettings;
  final String settingsLabel;
  final String? emptyHintText;

  @override
  Widget build(BuildContext context) {
    final hasCoordinates = coordinates != null;
    final accuracyMeters = coordinates?.accuracyMeters;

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
                flex: 3,
                child: Text(
                  isLoading
                      ? 'Fetching your current GPS position...'
                      : (coordinates?.areaLabel ??
                          emptyHintText ??
                          'Tap any waste marker to inspect report details'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (isLiveTrackingActive) ...[
                const SizedBox(width: 6),
                Container(
                  key: const ValueKey('map_live_tracking_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGreen,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
              if (accuracyMeters != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.mintSurface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '±${accuracyMeters}m',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.deepForest,
                    ),
                  ),
                ),
              ],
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

class _HeatmapStatusStrip extends StatelessWidget {
  const _HeatmapStatusStrip({
    required this.isLoading,
    required this.errorMessage,
    required this.isEmpty,
    required this.onRetry,
  });

  final bool isLoading;
  final String? errorMessage;
  final bool isEmpty;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.subtleDivider),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.alertCoral,
              ),
            ),
            SizedBox(width: 8),
            Flexible(
              child: Text(
                'Loading active waste heatmap...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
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
              Icons.thermostat_rounded,
              size: 16,
              color: AppColors.alertCoral,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                errorMessage!,
                style: const TextStyle(
                  fontSize: 11.5,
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
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );
    }

    if (isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.subtleDivider),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              size: 15,
              color: AppColors.primaryGreen,
            ),
            SizedBox(width: 7),
            Flexible(
              child: Text(
                'No active waste hotspots in this view.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
