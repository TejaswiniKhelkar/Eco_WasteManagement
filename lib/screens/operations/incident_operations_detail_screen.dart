import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../models/auth_models.dart';
import '../../models/incident_operations_models.dart';
import '../../models/notification_models.dart';
import '../../models/report_waste_models.dart';
import '../../models/waste_report.dart';
import '../../services/camera_service.dart';
import '../../services/image_compression_service.dart';
import '../../services/incident_operations_service.dart';
import '../../services/location_service.dart';
import '../../services/notification_service.dart';
import '../../services/waste_report_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design_system/design_system.dart';
import '../../widgets/operations/cleanup_proof_card.dart';
import '../../widgets/operations/status_history_card.dart';
import '../../widgets/reports/waste_report_badges.dart';
import '../../widgets/reports/waste_report_image.dart';
import '../map_screen.dart';

/// Complete incident lifecycle screen supporting municipal authority dispatch,
/// workflow status progression, collection-team proof submission/resubmission,
/// and authority proof verification or rejection with audit history.
class IncidentOperationsDetailScreen extends StatefulWidget {
  const IncidentOperationsDetailScreen({
    super.key,
    required this.incidentId,
    required this.session,
    required this.operationsService,
    this.notificationService,
    this.cameraService = const ImagePickerCameraService(),
    this.compressionService = const FlutterImageCompressionService(),
    this.locationService = const GeolocatorLocationService(),
    this.reportService,
    this.mapTileProvider,
  });

  final String incidentId;
  final AuthUserSession session;
  final IncidentOperationsService operationsService;
  final NotificationService? notificationService;
  final CameraService cameraService;
  final ImageCompressionService compressionService;
  final LocationService locationService;
  final WasteReportService? reportService;
  final TileProvider? mapTileProvider;

  @override
  State<IncidentOperationsDetailScreen> createState() =>
      _IncidentOperationsDetailScreenState();
}

class _IncidentOperationsDetailScreenState
    extends State<IncidentOperationsDetailScreen> {
  final TextEditingController _proofNoteController = TextEditingController();
  StreamSubscription<IncidentRealtimeEvent>? _realtimeSub;

  bool _isLoading = true;
  bool _isSubmittingAction = false;
  String? _errorMessage;
  bool _isUnauthorizedError = false;
  OperationalIncidentDetail? _detail;

  String? _selectedTeamId;
  Uint8List? _draftProofBytes;
  String? _draftProofName;

  bool get _hasOperationalAccess {
    if (widget.session.resolveAuthorizationError() != null) return false;
    return widget.session.isSuperAdmin ||
        widget.session.isMunicipalAuthority ||
        widget.session.isCollectionTeam;
  }

  bool get _canAuthorityManage =>
      widget.session.resolveAuthorizationError() == null &&
      (widget.session.isSuperAdmin || widget.session.isMunicipalAuthority);

  bool get _canUploadProof =>
      widget.session.resolveAuthorizationError() == null &&
      (widget.session.isSuperAdmin || widget.session.isCollectionTeam);

  @override
  void initState() {
    super.initState();
    if (_hasOperationalAccess) {
      _realtimeSub = widget.notificationService?.incidentUpdates.listen((evt) {
        if (mounted &&
            (evt.incidentId == null || evt.incidentId == widget.incidentId)) {
          _loadDetail();
        }
      });
      _loadDetail();
    } else {
      _isLoading = false;
      _isUnauthorizedError = true;
      _errorMessage =
          'Operational incident controls are restricted to authorized personnel.';
    }
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    _proofNoteController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isUnauthorizedError = false;
    });

    try {
      final detail = await widget.operationsService.fetchIncidentDetail(
        session: widget.session,
        incidentId: widget.incidentId,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _selectedTeamId = detail.incident.assignedTeamId;
        _isLoading = false;
      });
    } on IncidentOperationsException catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.message;
        _isUnauthorizedError = err.kind == OperationsFailureKind.unauthorized;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load incident details right now.';
        _isLoading = false;
      });
    }
  }

  Future<void> _pickProofPhoto(PhotoSource source) async {
    if (_isSubmittingAction) return;
    final pickResult = await widget.cameraService.pickPhoto(source);
    if (!mounted) return;

    if (pickResult.status == PhotoPickStatus.cancelled) {
      return;
    }

    if (!pickResult.isSuccess || pickResult.bytes == null) {
      _showMessage(
        pickResult.message ?? 'Unable to capture or select cleanup photo.',
        isError: true,
      );
      return;
    }

    try {
      final compressed = await widget.compressionService.compressImage(
        sourceBytes: pickResult.bytes!,
        fileName: pickResult.fileName ?? 'cleanup_proof.jpg',
        tempPath: pickResult.tempPath,
      );
      if (!mounted) return;
      setState(() {
        _draftProofBytes = compressed.bytes;
        _draftProofName = compressed.fileName;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _draftProofBytes = pickResult.bytes;
        _draftProofName = pickResult.fileName ?? 'cleanup_proof.jpg';
      });
    }
  }

  Future<void> _submitProof() async {
    final bytes = _draftProofBytes;
    if (bytes == null || bytes.isEmpty || _isSubmittingAction) return;

    setState(() => _isSubmittingAction = true);
    try {
      await widget.operationsService.submitCleanupProof(
        session: widget.session,
        incidentId: widget.incidentId,
        proofBytes: bytes,
        fileName: _draftProofName ?? 'cleanup_proof.jpg',
        note: _proofNoteController.text.trim(),
      );
      if (!mounted) return;
      _draftProofBytes = null;
      _draftProofName = null;
      _proofNoteController.clear();
      _showMessage('Cleanup proof submitted for authority verification.');
      await _loadDetail();
    } on IncidentOperationsException catch (err) {
      if (mounted) _showMessage(err.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingAction = false);
    }
  }

  Future<void> _assignSelectedTeam() async {
    final detail = _detail;
    if (detail == null || _selectedTeamId == null || _isSubmittingAction) return;
    final team = detail.eligibleTeams
        .where((t) => t.id == _selectedTeamId)
        .firstOrNull;
    if (team == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Collection Team'),
        content: Text(
          'Assign this ${detail.incident.category.label} incident at ${detail.incident.displayLocation} to "${team.name}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirm Assignment'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSubmittingAction = true);
    try {
      await widget.operationsService.assignTeam(
        session: widget.session,
        incidentId: widget.incidentId,
        team: team,
      );
      if (!mounted) return;
      _showMessage('Assigned to ${team.name}.');
      await _loadDetail();
    } on IncidentOperationsException catch (err) {
      if (mounted) _showMessage(err.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingAction = false);
    }
  }

  Future<void> _transitionStatus(WasteReportStatus nextStatus) async {
    if (_isSubmittingAction) return;
    setState(() => _isSubmittingAction = true);
    try {
      await widget.operationsService.transitionStatus(
        session: widget.session,
        incidentId: widget.incidentId,
        nextStatus: nextStatus,
      );
      if (!mounted) return;
      _showMessage('Status updated to ${nextStatus.label}.');
      await _loadDetail();
    } on IncidentOperationsException catch (err) {
      if (mounted) _showMessage(err.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingAction = false);
    }
  }

  Future<void> _approveAndVerifyProof() async {
    if (_isSubmittingAction) return;
    final note = await showDialog<String?>(
      context: context,
      builder: (_) => const _VerifyProofDialog(),
    );
    if (note == null || !mounted) return;

    setState(() => _isSubmittingAction = true);
    try {
      await widget.operationsService.verifyCleanup(
        session: widget.session,
        incidentId: widget.incidentId,
        note: note.trim().isEmpty ? null : note.trim(),
      );
      if (!mounted) return;
      _showMessage('Cleanup verified and incident marked Resolved.');
      await _loadDetail();
    } on IncidentOperationsException catch (err) {
      if (mounted) _showMessage(err.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingAction = false);
    }
  }

  Future<void> _rejectProof() async {
    if (_isSubmittingAction) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectProofDialog(),
    );
    if (reason == null || reason.trim().isEmpty || !mounted) return;

    setState(() => _isSubmittingAction = true);
    try {
      await widget.operationsService.rejectCleanupProof(
        session: widget.session,
        incidentId: widget.incidentId,
        rejectionReason: reason,
      );
      if (!mounted) return;
      _showMessage('Proof rejected. Incident returned for resubmission.');
      await _loadDetail();
    } on IncidentOperationsException catch (err) {
      if (mounted) _showMessage(err.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSubmittingAction = false);
    }
  }

  void _openOnMap(OperationalIncident incident) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text('${incident.category.label} Location'),
          ),
          body: MapScreen(
            isActive: true,
            focusedReport: incident.toFocusedMapReport(),
            locationService: widget.locationService,
            reportService: widget.reportService,
            tileProvider: widget.mapTileProvider,
          ),
        ),
      ),
    );
  }

  void _showMessage(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.alertCoral : AppColors.deepForest,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Incident Operations'),
        actions: _hasOperationalAccess
            ? [
                IconButton(
                  tooltip: 'Refresh Incident',
                  onPressed: _isLoading ? null : _loadDetail,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ]
            : null,
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: SafeArea(
          child: _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(
        key: ValueKey('op_detail_loading'),
        child: CircularProgressIndicator(),
      );
    }

    if (_errorMessage != null || _detail == null) {
      return Center(
        key: ValueKey(
          _isUnauthorizedError ? 'op_detail_unauthorized' : 'op_detail_error',
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: EcoLayeredCard(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isUnauthorizedError
                        ? Icons.lock_outline_rounded
                        : Icons.error_outline_rounded,
                    size: 36,
                    color: AppColors.alertCoral,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _isUnauthorizedError
                        ? 'Access Denied'
                        : 'Unable to Load Incident',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _errorMessage ?? 'Incident details unavailable.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (!_isUnauthorizedError)
                    FilledButton.icon(
                      onPressed: _loadDetail,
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

    final detail = _detail!;
    final inc = detail.incident;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _IncidentSummaryCard(
                incident: inc,
                descriptions: detail.descriptions,
                evidencePaths: detail.evidencePaths,
                onOpenMap: () => _openOnMap(inc),
              ),
              if (_canAuthorityManage &&
                  inc.status != WasteReportStatus.resolved) ...[
                const SizedBox(height: AppSpacing.md),
                _AuthorityControlsCard(
                  incident: inc,
                  eligibleTeams: detail.eligibleTeams,
                  selectedTeamId: _selectedTeamId,
                  isBusy: _isSubmittingAction,
                  onTeamChanged: (id) => setState(() => _selectedTeamId = id),
                  onAssignTeam: _assignSelectedTeam,
                  onTransitionStatus: _transitionStatus,
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              CleanupProofCard(
                incident: inc,
                canUploadProof: _canUploadProof,
                canVerifyOrReject: _canAuthorityManage,
                isBusy: _isSubmittingAction,
                noteController: _proofNoteController,
                draftProofBytes: _draftProofBytes,
                draftProofName: _draftProofName,
                onClearDraftProof: () => setState(() {
                  _draftProofBytes = null;
                  _draftProofName = null;
                }),
                onPickProofPhoto: _pickProofPhoto,
                onSubmitProof: _submitProof,
                onApproveProof: _approveAndVerifyProof,
                onRejectProof: _rejectProof,
              ),
              const SizedBox(height: AppSpacing.md),
              StatusHistoryCard(entries: detail.history),
            ],
          ),
        ),
      ),
    );
  }
}

class _IncidentSummaryCard extends StatelessWidget {
  const _IncidentSummaryCard({
    required this.incident,
    required this.descriptions,
    required this.evidencePaths,
    required this.onOpenMap,
  });

  final OperationalIncident incident;
  final List<String> descriptions;
  final List<String> evidencePaths;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    final primaryImage = incident.evidenceImagePath ??
        (evidencePaths.isNotEmpty ? evidencePaths.first : null);
    final hasImage =
        (incident.evidenceImageBytes != null &&
            incident.evidenceImageBytes!.isNotEmpty) ||
        (primaryImage != null && primaryImage.isNotEmpty);

    return EcoLayeredCard(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              WasteCategoryBadge(category: incident.category),
              WasteReportStatusBadge(status: incident.status),
              Chip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  '${incident.reportCount} citizen ${incident.reportCount == 1 ? 'report' : 'reports'}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            incident.displayLocation,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            'GPS: ${incident.latitude.toStringAsFixed(5)}, ${incident.longitude.toStringAsFixed(5)}'
            '${incident.wardName != null && incident.wardName!.isNotEmpty ? ' • ${incident.wardName}' : ''}',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.textMuted,
            ),
          ),
          if (hasImage) ...[
            const SizedBox(height: AppSpacing.md),
            WasteReportImage(
              imagePath: primaryImage ?? '',
              imageBytes: incident.evidenceImageBytes,
              category: incident.category,
              height: 190,
            ),
          ],
          if (incident.description.isNotEmpty || descriptions.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              descriptions.isNotEmpty
                  ? descriptions.first
                  : incident.description,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  incident.hasAssignedTeam
                      ? 'Assigned Team: ${incident.assignedTeamName ?? incident.assignedTeamId}'
                      : 'No collection team assigned',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: incident.hasAssignedTeam
                        ? AppColors.deepForest
                        : AppColors.warningAmber,
                  ),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('detail_open_map_button'),
                  onPressed: onOpenMap,
                  icon: const Icon(Icons.map_outlined, size: 17),
                  label: const Text('Open on Map'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthorityControlsCard extends StatelessWidget {
  const _AuthorityControlsCard({
    required this.incident,
    required this.eligibleTeams,
    required this.selectedTeamId,
    required this.isBusy,
    required this.onTeamChanged,
    required this.onAssignTeam,
    required this.onTransitionStatus,
  });

  final OperationalIncident incident;
  final List<CollectionTeamOption> eligibleTeams;
  final String? selectedTeamId;
  final bool isBusy;
  final ValueChanged<String?> onTeamChanged;
  final VoidCallback onAssignTeam;
  final ValueChanged<WasteReportStatus> onTransitionStatus;

  @override
  Widget build(BuildContext context) {
    final validSelected = eligibleTeams.any((t) => t.id == selectedTeamId)
        ? selectedTeamId
        : null;

    return EcoLayeredCard(
      key: const ValueKey('authority_dispatch_controls_card'),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.admin_panel_settings_outlined,
                size: 19,
                color: AppColors.primaryGreen,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Authority Dispatch & Status Controls',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (eligibleTeams.isEmpty)
            const Text(
              'No active eligible collection teams are registered for this authority.',
              style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 460;
                final dropdown = DropdownButtonFormField<String?>(
                  key: const ValueKey('assign_team_dropdown'),
                  initialValue: validSelected,
                  isExpanded: true,
                  isDense: true,
                  decoration: InputDecoration(
                    labelText: 'Eligible Collection Team',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadii.sm),
                    ),
                  ),
                  items: [
                    for (final team in eligibleTeams)
                      DropdownMenuItem<String?>(
                        value: team.id,
                        child: Text(
                          team.vehicleCode != null &&
                                  team.vehicleCode!.isNotEmpty
                              ? '${team.name} (${team.vehicleCode})'
                              : team.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: isBusy ? null : onTeamChanged,
                );

                final assignBtn = FilledButton.icon(
                  key: const ValueKey('assign_team_button'),
                  onPressed: isBusy || validSelected == null
                      ? null
                      : onAssignTeam,
                  icon: const Icon(Icons.assignment_ind_outlined, size: 17),
                  label: Text(
                    incident.hasAssignedTeam ? 'Reassign Team' : 'Assign Team',
                  ),
                );

                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      dropdown,
                      const SizedBox(height: AppSpacing.sm),
                      assignBtn,
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: dropdown),
                    const SizedBox(width: AppSpacing.sm),
                    assignBtn,
                  ],
                );
              },
            ),
          const SizedBox(height: AppSpacing.md),
          const Text(
            'Workflow Status Progression',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: [
              for (final status in const [
                WasteReportStatus.submitted,
                WasteReportStatus.underReview,
                WasteReportStatus.inProgress,
              ])
                ChoiceChip(
                  key: ValueKey('op_status_chip_${status.apiKey}'),
                  label: Text(status.label),
                  selected: incident.status == status,
                  onSelected: isBusy || incident.status == status
                      ? null
                      : (_) => onTransitionStatus(status),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Status advances to Resolved strictly after cleanup proof is verified below.',
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _VerifyProofDialog extends StatefulWidget {
  const _VerifyProofDialog();

  @override
  State<_VerifyProofDialog> createState() => _VerifyProofDialogState();
}

class _VerifyProofDialogState extends State<_VerifyProofDialog> {
  final TextEditingController _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Verify Cleanup & Resolve'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Confirming verification will mark submitted cleanup evidence as verified and transition this incident to Resolved.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('verify_note_field'),
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Verification note (optional)',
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
          key: const ValueKey('confirm_verify_dialog_button'),
          onPressed: () => Navigator.of(context).pop(_noteCtrl.text),
          child: const Text('Verify & Resolve'),
        ),
      ],
    );
  }
}

class _RejectProofDialog extends StatefulWidget {
  const _RejectProofDialog();

  @override
  State<_RejectProofDialog> createState() => _RejectProofDialogState();
}

class _RejectProofDialogState extends State<_RejectProofDialog> {
  final TextEditingController _reasonCtrl = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reject Cleanup Proof'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Provide a clear reason so the collection team can perform follow-up work and resubmit corrected evidence.',
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('reject_reason_field'),
              controller: _reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Rejection reason *',
                hintText: 'e.g., Plastic debris still remains near drain',
                errorText: _validationError,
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
          key: const ValueKey('confirm_reject_dialog_button'),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.alertCoral,
          ),
          onPressed: () {
            final val = _reasonCtrl.text.trim();
            if (val.isEmpty) {
              setState(() {
                _validationError = 'Rejection reason is required';
              });
              return;
            }
            Navigator.of(context).pop(val);
          },
          child: const Text('Reject Proof'),
        ),
      ],
    );
  }
}
