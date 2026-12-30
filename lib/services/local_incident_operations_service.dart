import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/auth_models.dart';
import '../models/incident_operations_models.dart';
import '../models/waste_report.dart';
import 'incident_operations_service.dart';
import 'waste_report_service.dart';

/// Deterministic local [IncidentOperationsService] for offline/demo mode and
/// automated verification, enforcing the same RBAC, jurisdiction, proof
/// verification, and rejection rules as PostgreSQL migration `0011`.
class LocalIncidentOperationsService implements IncidentOperationsService {
  LocalIncidentOperationsService({
    this.reportService,
    List<OperationalIncident>? seedIncidents,
    List<CollectionTeamOption>? teams,
    Map<String, List<IncidentStatusHistoryEntry>>? initialHistory,
    Map<String, String>? submittedByUserId,
  })  : _teams = List<CollectionTeamOption>.from(teams ?? const []),
        _submittedByUser = Map<String, String>.from(submittedByUserId ?? const {}) {
    if (seedIncidents != null) {
      for (final item in seedIncidents) {
        _incidents[item.incidentId] = item;
        _history[item.incidentId] = List<IncidentStatusHistoryEntry>.from(
          initialHistory?[item.incidentId] ??
              [
                IncidentStatusHistoryEntry(
                  id: 'hist-${item.incidentId}-init',
                  incidentId: item.incidentId,
                  fromStatus: null,
                  toStatus: item.status,
                  actorRoleLabel: 'Citizen Reporter',
                  note: 'Initial canonical waste incident logged',
                  createdAt: item.createdAt,
                ),
              ],
        );
      }
    }
  }

  final WasteReportService? reportService;
  final Map<String, OperationalIncident> _incidents = {};
  final Map<String, List<IncidentStatusHistoryEntry>> _history = {};
  final List<CollectionTeamOption> _teams;
  final Map<String, String> _submittedByUser;
  final ValueNotifier<int> _changes = ValueNotifier<int>(0);
  bool _syncedFromReports = false;
  int _seq = 1;

  @override
  ValueListenable<int> get changes => _changes;

  Future<void> _ensureSeeded() async {
    if (_incidents.isNotEmpty || _syncedFromReports || reportService == null) {
      return;
    }
    _syncedFromReports = true;
    final reports = await reportService!.fetchReports();
    for (final r in reports) {
      final incId = (r.incidentId != null && r.incidentId!.trim().isNotEmpty)
          ? r.incidentId!.trim()
          : 'INC-${r.id}';
      final existing = _incidents[incId];
      if (existing == null) {
        final proofStatus = r.status == WasteReportStatus.resolved
            ? CleanupVerificationStatus.verified
            : CleanupVerificationStatus.none;
        _incidents[incId] = OperationalIncident(
          incidentId: incId,
          category: r.category,
          status: r.status,
          reportCount: 1,
          priorityScore: 1,
          latitude: r.latitude,
          longitude: r.longitude,
          addressText: r.locationLabel,
          wardId: r.areaId,
          wardName: r.areaId,
          description: r.description,
          evidenceImagePath: r.imagePath,
          evidenceImageBytes: r.imageBytes,
          createdAt: r.reportedAt,
          updatedAt: r.updatedAt ?? r.reportedAt,
          resolvedAt: r.status == WasteReportStatus.resolved
              ? (r.updatedAt ?? r.reportedAt)
              : null,
          resolution: ResolutionProofRecord(
            verificationStatus: proofStatus,
            verifiedAt: proofStatus == CleanupVerificationStatus.verified
                ? (r.updatedAt ?? r.reportedAt)
                : null,
          ),
        );
        _history[incId] = [
          IncidentStatusHistoryEntry(
            id: 'hist-$incId-0',
            incidentId: incId,
            fromStatus: null,
            toStatus: r.status,
            actorRoleLabel: 'Citizen Reporter',
            note: 'Reported locally',
            createdAt: r.reportedAt,
          ),
        ];
      } else {
        _incidents[incId] = existing.copyWith(
          reportCount: existing.reportCount + 1,
          priorityScore: existing.priorityScore + 1,
        );
      }
    }
  }

  bool _canAuthorityAccessIncident(
    AuthUserSession session,
    OperationalIncident incident,
  ) {
    if (session.isSuperAdmin) return true;
    final authIds = session.activeAuthorities.map((a) => a.authorityId).toSet();
    if (incident.assignedAuthorityId == null) return true;
    return authIds.contains(incident.assignedAuthorityId);
  }

  bool _canTeamAccessIncident(
    AuthUserSession session,
    OperationalIncident incident,
  ) {
    if (session.isSuperAdmin) return true;
    final teamIds = session.activeTeams.map((t) => t.teamId).toSet();
    return incident.assignedTeamId != null &&
        teamIds.contains(incident.assignedTeamId);
  }

  @override
  Future<List<OperationalIncident>> fetchAuthorityIncidents({
    required AuthUserSession session,
    String? wardId,
    WasteReportStatus? statusFilter,
    bool onlyUnassignedTeam = false,
    String searchQuery = '',
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    await _ensureSeeded();

    final query = searchQuery.trim().toLowerCase();
    final results = _incidents.values.where((inc) {
      if (!_canAuthorityAccessIncident(session, inc)) return false;
      if (wardId != null && inc.wardId != wardId) return false;
      if (statusFilter != null && inc.status != statusFilter) return false;
      if (onlyUnassignedTeam && inc.hasAssignedTeam) return false;
      if (query.isNotEmpty) {
        final hay = [
          inc.incidentId,
          inc.addressText ?? '',
          inc.wardName ?? '',
          inc.category.label,
          inc.description,
        ].join(' ').toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    return List<OperationalIncident>.unmodifiable(results);
  }

  @override
  Future<List<OperationalIncident>> fetchTeamIncidents({
    required AuthUserSession session,
    WasteReportStatus? statusFilter,
    String searchQuery = '',
  }) async {
    OperationsAuthorizationGuard.ensureTeamOrAdmin(session);
    await _ensureSeeded();

    final query = searchQuery.trim().toLowerCase();
    final results = _incidents.values.where((inc) {
      if (!_canTeamAccessIncident(session, inc)) return false;
      if (statusFilter != null && inc.status != statusFilter) return false;
      if (query.isNotEmpty) {
        final hay = [
          inc.incidentId,
          inc.addressText ?? '',
          inc.wardName ?? '',
          inc.category.label,
          inc.description,
        ].join(' ').toLowerCase();
        if (!hay.contains(query)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    return List<OperationalIncident>.unmodifiable(results);
  }

  @override
  Future<OperationalIncidentDetail> fetchIncidentDetail({
    required AuthUserSession session,
    required String incidentId,
  }) async {
    OperationsAuthorizationGuard.ensureOperationalMember(session);
    await _ensureSeeded();

    final incident = _incidents[incidentId];
    if (incident == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.notFound,
        message: 'Waste incident not found.',
      );
    }

    final permitted = session.isSuperAdmin ||
        (session.isMunicipalAuthority &&
            _canAuthorityAccessIncident(session, incident)) ||
        (session.isCollectionTeam && _canTeamAccessIncident(session, incident));
    if (!permitted) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Not authorized to view this incident.',
      );
    }

    final teams = (session.isSuperAdmin || session.isMunicipalAuthority)
        ? await fetchEligibleTeams(
            session: session,
            authorityId: incident.assignedAuthorityId,
          )
        : const <CollectionTeamOption>[];

    return OperationalIncidentDetail(
      incident: incident,
      history: List<IncidentStatusHistoryEntry>.unmodifiable(
        _history[incidentId] ?? const [],
      ),
      eligibleTeams: teams,
      evidencePaths: [
        if (incident.evidenceImagePath != null &&
            incident.evidenceImagePath!.isNotEmpty)
          incident.evidenceImagePath!,
      ],
      descriptions: [
        if (incident.description.isNotEmpty) incident.description,
      ],
    );
  }

  @override
  Future<List<CollectionTeamOption>> fetchEligibleTeams({
    required AuthUserSession session,
    String? authorityId,
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    final authIds = session.activeAuthorities.map((a) => a.authorityId).toSet();

    final eligible = _teams.where((t) {
      if (!t.isActive) return false;
      if (authorityId != null && t.authorityId != authorityId) return false;
      if (!session.isSuperAdmin && !authIds.contains(t.authorityId)) {
        return false;
      }
      return true;
    }).toList(growable: false);

    return List<CollectionTeamOption>.unmodifiable(eligible);
  }

  @override
  Future<OperationalIncident> assignTeam({
    required AuthUserSession session,
    required String incidentId,
    required CollectionTeamOption team,
    String? note,
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    await _ensureSeeded();

    final incident = _incidents[incidentId];
    if (incident == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.notFound,
        message: 'Waste incident not found.',
      );
    }
    if (!_canAuthorityAccessIncident(session, incident)) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Incident is outside your municipal authority jurisdiction.',
      );
    }
    if (!team.isActive) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message: 'Target collection team is inactive.',
      );
    }
    if (!session.isSuperAdmin) {
      final authIds = session.activeAuthorities.map((a) => a.authorityId).toSet();
      if (!authIds.contains(team.authorityId) ||
          (incident.assignedAuthorityId != null &&
              incident.assignedAuthorityId != team.authorityId)) {
        throw const IncidentOperationsException(
          kind: OperationsFailureKind.unauthorized,
          message: 'Cannot assign a collection team outside your authority.',
        );
      }
    }
    if (incident.status == WasteReportStatus.resolved) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message: 'Resolved incidents cannot be reassigned.',
      );
    }

    final now = DateTime.now();
    final nextStatus = incident.status == WasteReportStatus.submitted
        ? WasteReportStatus.underReview
        : incident.status;

    final updated = incident.copyWith(
      assignedAuthorityId: incident.assignedAuthorityId ?? team.authorityId,
      assignedAuthorityName:
          incident.assignedAuthorityName ?? team.authorityName,
      assignedTeamId: team.id,
      assignedTeamName: team.name,
      status: nextStatus,
      updatedAt: now,
    );
    _incidents[incidentId] = updated;

    _appendHistory(
      incidentId: incidentId,
      from: incident.status,
      to: nextStatus,
      roleLabel: _roleLabel(session),
      note: (note != null && note.trim().isNotEmpty)
          ? note.trim()
          : 'Assigned to collection team: ${team.name}',
      at: now,
    );
    _changes.value++;
    return updated;
  }

  @override
  Future<OperationalIncident> transitionStatus({
    required AuthUserSession session,
    required String incidentId,
    required WasteReportStatus nextStatus,
    String? note,
  }) async {
    OperationsAuthorizationGuard.ensureOperationalMember(session);
    if (nextStatus == WasteReportStatus.resolved) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message:
            'Incidents cannot be marked resolved without verified cleanup proof.',
      );
    }
    await _ensureSeeded();

    final incident = _incidents[incidentId];
    if (incident == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.notFound,
        message: 'Waste incident not found.',
      );
    }
    final isAuthority = session.isSuperAdmin ||
        (session.isMunicipalAuthority &&
            _canAuthorityAccessIncident(session, incident));
    final isTeam =
        session.isCollectionTeam && _canTeamAccessIncident(session, incident);
    if (!isAuthority && !isTeam) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Not authorized to update this incident.',
      );
    }
    if (incident.status == WasteReportStatus.resolved && !isAuthority) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Only authority staff or admins may reopen a resolved incident.',
      );
    }

    final now = DateTime.now();
    final updated = incident.copyWith(
      status: nextStatus,
      updatedAt: now,
      clearResolvedAt: true,
      resolution: incident.status == WasteReportStatus.resolved
          ? ResolutionProofRecord(
              verificationStatus: CleanupVerificationStatus.pending,
              proofImagePath: incident.resolution.proofImagePath,
              proofImageBytes: incident.resolution.proofImageBytes,
              resolutionNotes: incident.resolution.resolutionNotes,
              collectedAt: incident.resolution.collectedAt,
            )
          : incident.resolution,
    );
    _incidents[incidentId] = updated;
    _appendHistory(
      incidentId: incidentId,
      from: incident.status,
      to: nextStatus,
      roleLabel: _roleLabel(session),
      note: note?.trim(),
      at: now,
    );
    _changes.value++;
    return updated;
  }

  @override
  Future<OperationalIncident> submitCleanupProof({
    required AuthUserSession session,
    required String incidentId,
    required Uint8List proofBytes,
    required String fileName,
    String? note,
  }) async {
    OperationsAuthorizationGuard.ensureOperationalMember(session);
    if (proofBytes.isEmpty) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.invalidInput,
        message: 'Please capture or attach a cleanup proof photograph.',
      );
    }
    if (proofBytes.length > 5 * 1024 * 1024) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.invalidInput,
        message: 'Cleanup proof exceeds 5 MB upload limit.',
      );
    }
    await _ensureSeeded();

    final incident = _incidents[incidentId];
    if (incident == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.notFound,
        message: 'Waste incident not found.',
      );
    }

    final authorized = session.isSuperAdmin ||
        (session.isCollectionTeam && _canTeamAccessIncident(session, incident)) ||
        (session.isMunicipalAuthority &&
            _canAuthorityAccessIncident(session, incident));
    if (!authorized) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Not authorized to submit proof for this incident.',
      );
    }
    if (incident.status == WasteReportStatus.resolved) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message: 'Incident is already resolved and verified.',
      );
    }

    final now = DateTime.now();
    final nextStatus = (incident.status == WasteReportStatus.submitted ||
            incident.status == WasteReportStatus.underReview)
        ? WasteReportStatus.inProgress
        : incident.status;
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? note.trim()
        : 'Collection proof submitted; pending municipal authority verification';

    final updated = incident.copyWith(
      status: nextStatus,
      updatedAt: now,
      resolution: ResolutionProofRecord(
        verificationStatus: CleanupVerificationStatus.pending,
        proofImagePath: '${session.userId}/resolutions/$fileName',
        proofImageBytes: proofBytes,
        resolutionNotes: cleanNote,
        collectedAt: now,
      ),
    );
    _incidents[incidentId] = updated;
    _submittedByUser[incidentId] = session.userId;

    _appendHistory(
      incidentId: incidentId,
      from: incident.status,
      to: nextStatus,
      roleLabel: _roleLabel(session),
      note: cleanNote,
      at: now,
    );
    _changes.value++;
    return updated;
  }

  @override
  Future<OperationalIncident> verifyCleanup({
    required AuthUserSession session,
    required String incidentId,
    String? note,
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    await _ensureSeeded();

    final incident = _incidents[incidentId];
    if (incident == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.notFound,
        message: 'Waste incident not found.',
      );
    }
    if (!_canAuthorityAccessIncident(session, incident)) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Not authorized to verify incidents outside your authority.',
      );
    }
    if (!incident.resolution.hasProofImage ||
        incident.resolution.isRejected) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message:
            'Active cleanup proof image must be submitted before authority verification.',
      );
    }
    if (_submittedByUser[incidentId] == session.userId &&
        session.isCollectionTeam &&
        !session.isSuperAdmin) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Collection submitter cannot self-verify their own submission.',
      );
    }

    final now = DateTime.now();
    final cleanNote = (note != null && note.trim().isNotEmpty)
        ? note.trim()
        : 'Resolution verified by municipal authority';

    final updated = incident.copyWith(
      status: WasteReportStatus.resolved,
      updatedAt: now,
      resolvedAt: now,
      resolution: ResolutionProofRecord(
        verificationStatus: CleanupVerificationStatus.verified,
        proofImagePath: incident.resolution.proofImagePath,
        proofImageBytes: incident.resolution.proofImageBytes,
        resolutionNotes: cleanNote,
        collectedAt: incident.resolution.collectedAt,
        verifiedAt: now,
      ),
    );
    _incidents[incidentId] = updated;

    _appendHistory(
      incidentId: incidentId,
      from: incident.status,
      to: WasteReportStatus.resolved,
      roleLabel: _roleLabel(session),
      note: cleanNote,
      at: now,
    );

    // Sync matching citizen report status if backed by local report service.
    final reportsRepo = reportService;
    if (reportsRepo != null) {
      final reports = await reportsRepo.fetchReports();
      for (final r in reports) {
        final key = (r.incidentId != null && r.incidentId!.isNotEmpty)
            ? r.incidentId!
            : 'INC-${r.id}';
        if (key == incidentId && r.status != WasteReportStatus.resolved) {
          await reportsRepo.updateReportStatus(
            reportId: r.id,
            status: WasteReportStatus.resolved,
          );
        }
      }
    }

    _changes.value++;
    return updated;
  }

  @override
  Future<OperationalIncident> rejectCleanupProof({
    required AuthUserSession session,
    required String incidentId,
    required String rejectionReason,
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    final reason = rejectionReason.trim();
    if (reason.isEmpty) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.invalidInput,
        message: 'A rejection reason is required when rejecting cleanup proof.',
      );
    }
    await _ensureSeeded();

    final incident = _incidents[incidentId];
    if (incident == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.notFound,
        message: 'Waste incident not found.',
      );
    }
    if (!_canAuthorityAccessIncident(session, incident)) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Not authorized to reject proof outside your authority.',
      );
    }
    if (incident.status == WasteReportStatus.resolved) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message: 'Verified resolved incidents cannot be rejected.',
      );
    }
    if (!incident.resolution.hasProofImage) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message: 'No cleanup proof submission exists to reject.',
      );
    }

    final now = DateTime.now();
    final updated = incident.copyWith(
      status: WasteReportStatus.inProgress,
      updatedAt: now,
      clearResolvedAt: true,
      resolution: ResolutionProofRecord(
        verificationStatus: CleanupVerificationStatus.rejected,
        proofImagePath: incident.resolution.proofImagePath,
        proofImageBytes: incident.resolution.proofImageBytes,
        resolutionNotes: incident.resolution.resolutionNotes,
        collectedAt: incident.resolution.collectedAt,
        rejectedAt: now,
        rejectionReason: reason,
      ),
    );
    _incidents[incidentId] = updated;

    _appendHistory(
      incidentId: incidentId,
      from: incident.status,
      to: WasteReportStatus.inProgress,
      roleLabel: _roleLabel(session),
      note: 'Cleanup proof rejected: $reason',
      at: now,
    );
    _changes.value++;
    return updated;
  }

  void _appendHistory({
    required String incidentId,
    required WasteReportStatus? from,
    required WasteReportStatus to,
    required String roleLabel,
    required DateTime at,
    String? note,
  }) {
    final list = _history.putIfAbsent(incidentId, () => []);
    list.add(
      IncidentStatusHistoryEntry(
        id: 'hist-$incidentId-${_seq++}',
        incidentId: incidentId,
        fromStatus: from,
        toStatus: to,
        actorRoleLabel: roleLabel,
        note: note,
        createdAt: at,
      ),
    );
  }

  String _roleLabel(AuthUserSession session) {
    return switch (session.primaryRole) {
      AppUserRole.admin => 'Administrator',
      AppUserRole.municipalAuthority => 'Municipal Authority',
      AppUserRole.collectionTeam => 'Collection Team',
      _ => 'Staff',
    };
  }
}
