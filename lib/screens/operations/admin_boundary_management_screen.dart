import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../models/auth_models.dart';
import '../../models/ward_geospatial_models.dart';
import '../../services/location_service.dart';
import '../../services/ward_geospatial_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design_system/design_system.dart';
import '../map_screen.dart';

/// Admin-only Ward Boundary Management console allowing authorized platform
/// administrators to audit missing boundaries, detect invalid geometries and
/// overlaps, upload official GeoJSON polygons, and inspect wards on the map.
class AdminBoundaryManagementScreen extends StatefulWidget {
  const AdminBoundaryManagementScreen({
    super.key,
    required this.session,
    required this.geospatialService,
    this.locationService = const GeolocatorLocationService(),
    this.mapTileProvider,
  });

  final AuthUserSession session;
  final WardGeospatialService geospatialService;
  final LocationService locationService;
  final TileProvider? mapTileProvider;

  @override
  State<AdminBoundaryManagementScreen> createState() =>
      _AdminBoundaryManagementScreenState();
}

class _AdminBoundaryManagementScreenState
    extends State<AdminBoundaryManagementScreen> {
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;
  bool _isUnauthorized = false;
  List<WardBoundaryRecord> _wards = const [];
  bool _onlyMissingBoundaries = false;

  bool get _isAuthorizedAdmin {
    if (widget.session.resolveAuthorizationError() != null) return false;
    return widget.session.isSuperAdmin;
  }

  @override
  void initState() {
    super.initState();
    if (_isAuthorizedAdmin) {
      _loadWards();
    } else {
      _isLoading = false;
      _isUnauthorized = true;
      _errorMessage =
          'Ward boundary administration is restricted exclusively to active Super Admins.';
    }
  }

  Future<void> _loadWards() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isUnauthorized = false;
    });

    try {
      final list = await widget.geospatialService.adminFetchAllWards(
        session: widget.session,
      );
      if (!mounted) return;
      setState(() {
        _wards = list;
        _isLoading = false;
      });
    } on WardGeospatialException catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.message;
        _isUnauthorized = err.kind == WardGeospatialFailureKind.unauthorized;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to inspect ward boundaries right now.';
        _isLoading = false;
      });
    }
  }

  Future<void> _openEditBoundaryDialog(WardBoundaryRecord ward) async {
    if (_isSaving) return;
    final submission = await showDialog<_BoundaryEditSubmission>(
      context: context,
      builder: (_) => _BoundaryGeoJsonDialog(ward: ward),
    );
    if (submission == null || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await widget.geospatialService.adminUpdateWardBoundary(
        session: widget.session,
        wardId: ward.wardId,
        polygons: submission.polygons,
        allowOverlap: submission.allowOverlap,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved GeoJSON boundary for ${ward.wardName}.')),
      );
      await _loadWards();
    } on WardGeospatialException catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err.message),
          backgroundColor: AppColors.alertCoral,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _openWardOnMap(WardBoundaryRecord ward) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text('${ward.wardName} Boundary'),
          ),
          body: MapScreen(
            isActive: true,
            initialShowWardBoundaries: true,
            initialSelectedWardId: ward.wardId,
            wardGeospatialService: widget.geospatialService,
            locationService: widget.locationService,
            tileProvider: widget.mapTileProvider,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Ward Boundary Management'),
        actions: _isAuthorizedAdmin
            ? [
                IconButton(
                  tooltip: 'Refresh Wards',
                  onPressed: _isLoading ? null : _loadWards,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ]
            : null,
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: SafeArea(child: _buildBody(context)),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(
        key: ValueKey('admin_boundaries_loading'),
        child: CircularProgressIndicator(),
      );
    }

    if (_isUnauthorized || _errorMessage != null) {
      return Center(
        key: ValueKey(
          _isUnauthorized
              ? 'admin_boundaries_unauthorized'
              : 'admin_boundaries_error',
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: EcoLayeredCard(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isUnauthorized
                        ? Icons.lock_outline_rounded
                        : Icons.error_outline_rounded,
                    size: 38,
                    color: AppColors.alertCoral,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _isUnauthorized
                        ? 'Access Denied'
                        : 'Unable to Load Ward Boundaries',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _errorMessage ?? 'Access restricted.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (!_isUnauthorized)
                    FilledButton.icon(
                      onPressed: _loadWards,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Go Back'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final missingCount = _wards.where((w) => !w.hasBoundary).length;
    final overlapCount = _wards.where((w) => w.hasOverlaps).length;
    final visibleWards = _onlyMissingBoundaries
        ? _wards.where((w) => !w.hasBoundary).toList(growable: false)
        : _wards;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EcoLayeredCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                borderRadius: AppRadii.lg,
                showBottomBevel: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Text(
                          'Registered Wards: ${_wards.length}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.deepForest,
                          ),
                        ),
                        Text(
                          'Missing Boundaries: $missingCount',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: missingCount > 0
                                ? AppColors.warningAmber
                                : AppColors.primaryGreen,
                          ),
                        ),
                        Text(
                          'Overlaps Detected: $overlapCount',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: overlapCount > 0
                                ? AppColors.alertCoral
                                : AppColors.primaryGreen,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Official municipal boundary datasets must be supplied in WGS84 GeoJSON format. EcoCycle never generates synthetic ward boundaries.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilterChip(
                      key: const ValueKey('filter_missing_boundaries_chip'),
                      label: const Text('Missing Boundaries Only'),
                      selected: _onlyMissingBoundaries,
                      onSelected: (v) =>
                          setState(() => _onlyMissingBoundaries = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (visibleWards.isEmpty)
                EcoLayeredCard(
                  key: const ValueKey('admin_boundaries_empty'),
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.map_outlined,
                        size: 36,
                        color: AppColors.textMuted,
                      ),
                      SizedBox(height: AppSpacing.sm),
                      Text(
                        'No Municipal Ward Dataset Found',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Official ward polygons must be supplied by the municipality.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: visibleWards.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (context, index) {
                    final ward = visibleWards[index];
                    return EcoLayeredCard(
                      key: ValueKey('admin_ward_card_${ward.wardId}'),
                      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
                      borderRadius: AppRadii.lg,
                      showBottomBevel: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                ward.wardName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(ward.level.label),
                              ),
                              _BoundaryHealthPill(ward: ward),
                            ],
                          ),
                          if (ward.hierarchySubtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              ward.hierarchySubtitle!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              children: [
                                if (ward.hasRenderablePolygons)
                                  TextButton.icon(
                                    key: ValueKey(
                                      'admin_view_ward_map_${ward.wardId}',
                                    ),
                                    onPressed: () => _openWardOnMap(ward),
                                    icon: const Icon(Icons.map_outlined, size: 16),
                                    label: const Text('View on Map'),
                                  ),
                                FilledButton.tonalIcon(
                                  key: ValueKey(
                                    'admin_edit_boundary_${ward.wardId}',
                                  ),
                                  onPressed: _isSaving
                                      ? null
                                      : () => _openEditBoundaryDialog(ward),
                                  icon: const Icon(Icons.edit_location_alt_outlined,
                                      size: 17),
                                  label: Text(
                                    ward.hasBoundary
                                        ? 'Update Boundary'
                                        : 'Add GeoJSON Boundary',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoundaryHealthPill extends StatelessWidget {
  const _BoundaryHealthPill({required this.ward});

  final WardBoundaryRecord ward;

  @override
  Widget build(BuildContext context) {
    final (String label, Color bg, Color fg) = !ward.hasBoundary
        ? ('Missing Boundary', AppColors.warningAmberBg, AppColors.warningAmber)
        : !ward.isGeometryValid
            ? ('Invalid Geometry', AppColors.alertCoralBg, AppColors.alertCoral)
            : ward.hasOverlaps
                ? ('Overlap (${ward.overlappingWardIds.length})',
                    AppColors.alertCoralBg, AppColors.alertCoral)
                : ('Valid Boundary', AppColors.softMint, AppColors.deepForest);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _BoundaryEditSubmission {
  const _BoundaryEditSubmission({
    required this.polygons,
    required this.allowOverlap,
  });

  final List<WardBoundaryPolygon> polygons;
  final bool allowOverlap;
}

class _BoundaryGeoJsonDialog extends StatefulWidget {
  const _BoundaryGeoJsonDialog({required this.ward});

  final WardBoundaryRecord ward;

  @override
  State<_BoundaryGeoJsonDialog> createState() => _BoundaryGeoJsonDialogState();
}

class _BoundaryGeoJsonDialogState extends State<_BoundaryGeoJsonDialog> {
  final TextEditingController _geoJsonCtrl = TextEditingController();
  bool _allowOverlap = false;
  String? _validationError;

  @override
  void dispose() {
    _geoJsonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Update ${widget.ward.wardName}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste official WGS84 GeoJSON Polygon or MultiPolygon coordinates.',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('admin_geojson_input_field'),
              controller: _geoJsonCtrl,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: 'GeoJSON Geometry *',
                hintText:
                    '{"type":"Polygon","coordinates":[[[77.59,12.97],[77.60,12.97],[77.60,12.98],[77.59,12.98],[77.59,12.97]]]}',
                errorText: _validationError,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _allowOverlap,
              onChanged: (v) => setState(() => _allowOverlap = v ?? false),
              title: const Text(
                'Allow overlapping same-level boundaries',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('admin_save_geojson_button'),
          onPressed: () {
            final parsed =
                WardBoundaryRecord.parseGeoJsonPolygons(_geoJsonCtrl.text.trim());
            if (parsed.isEmpty || parsed.any((p) => !p.isValid)) {
              setState(() {
                _validationError =
                    'Enter valid GeoJSON Polygon/MultiPolygon coordinates with non-zero area.';
              });
              return;
            }
            Navigator.of(context).pop(
              _BoundaryEditSubmission(
                polygons: parsed,
                allowOverlap: _allowOverlap,
              ),
            );
          },
          child: const Text('Save Boundary'),
        ),
      ],
    );
  }
}
