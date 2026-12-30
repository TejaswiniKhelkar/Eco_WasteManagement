import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/auth_models.dart';
import '../models/incident_operations_models.dart';
import '../models/waste_report.dart';
import 'incident_operations_service.dart';

typedef OperationsRpcCaller = Future<dynamic> Function(
  String functionName,
  Map<String, dynamic> params,
);

typedef ProofImageUploader = Future<String> Function({
  required String userId,
  required String incidentId,
  required Uint8List bytes,
  required String fileName,
});

/// Supabase RPC + Storage implementation of [IncidentOperationsService].
///
/// Reuses hardened database RPCs (`transition_incident_status`,
/// `submit_collection_completion`, `verify_incident_resolution`) and additive
/// operations RPCs from migration `0011`.
class SupabaseIncidentOperationsService implements IncidentOperationsService {
  SupabaseIncidentOperationsService({
    required SupabaseClient this.client,
    this.requestTimeout = const Duration(seconds: 15),
  })  : _rpcCaller = null,
        _userIdReader = null,
        proofUploader = null;

  @visibleForTesting
  SupabaseIncidentOperationsService.testable(
    this._rpcCaller, {
    String? Function()? currentUserId,
    this.proofUploader,
    this.requestTimeout = const Duration(seconds: 15),
  })  : client = null,
        _userIdReader = currentUserId;

  final SupabaseClient? client;
  final OperationsRpcCaller? _rpcCaller;
  final String? Function()? _userIdReader;
  final ProofImageUploader? proofUploader;
  final Duration requestTimeout;

  final ValueNotifier<int> _changes = ValueNotifier<int>(0);

  @override
  ValueListenable<int> get changes => _changes;

  String? get _currentUserId =>
      _userIdReader != null ? _userIdReader() : client?.auth.currentUser?.id;

  Future<dynamic> _invokeRpc(String fn, [Map<String, dynamic>? params]) {
    final caller = _rpcCaller;
    if (caller != null) {
      return caller(fn, params ?? const {});
    }
    return client!.rpc(fn, params: params);
  }

  Future<String> _uploadProofPhoto({
    required String userId,
    required String incidentId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final customUploader = proofUploader;
    if (customUploader != null) {
      return customUploader(
        userId: userId,
        incidentId: incidentId,
        bytes: bytes,
        fileName: fileName,
      );
    }

    final safeExt = fileName.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final path =
        '$userId/resolutions/${incidentId}_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

    await client!.storage
        .from(SupabaseConfig.reportImagesBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: safeExt == 'png' ? 'image/png' : 'image/jpeg',
            upsert: false,
          ),
        )
        .timeout(requestTimeout);
    return path;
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
    return _fetchOperationalQueue(
      wardId: wardId,
      statusFilter: statusFilter,
      onlyUnassignedTeam: onlyUnassignedTeam,
      searchQuery: searchQuery,
    );
  }

  @override
  Future<List<OperationalIncident>> fetchTeamIncidents({
    required AuthUserSession session,
    WasteReportStatus? statusFilter,
    String searchQuery = '',
  }) async {
    OperationsAuthorizationGuard.ensureTeamOrAdmin(session);
    final incidents = await _fetchOperationalQueue(
      statusFilter: statusFilter,
      searchQuery: searchQuery,
    );
    if (session.isSuperAdmin) return incidents;
    final teamIds = session.activeTeams.map((t) => t.teamId).toSet();
    return incidents
        .where(
          (i) => i.assignedTeamId != null && teamIds.contains(i.assignedTeamId),
        )
        .toList(growable: false);
  }

  Future<List<OperationalIncident>> _fetchOperationalQueue({
    String? wardId,
    WasteReportStatus? statusFilter,
    bool onlyUnassignedTeam = false,
    String searchQuery = '',
  }) async {
    if (_currentUserId == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Sign in is required to view operational incidents.',
      );
    }

    try {
      final response = await _invokeRpc('get_operational_incidents', {
        'p_ward_id': wardId,
        'p_status': statusFilter?.apiKey,
        'p_only_unassigned_team': onlyUnassignedTeam,
        'p_search': searchQuery.trim().isEmpty ? null : searchQuery.trim(),
        'p_limit': 150,
        'p_offset': 0,
      }).timeout(requestTimeout);

      final rows = (response as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();
      final list = <OperationalIncident>[];
      for (final row in rows) {
        final parsed = OperationalIncident.tryFromRpcJson(row);
        if (parsed != null) list.add(parsed);
      }
      return List<OperationalIncident>.unmodifiable(list);
    } on IncidentOperationsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Unable to load operational incidents.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Request timed out loading operational incidents.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  @override
  Future<OperationalIncidentDetail> fetchIncidentDetail({
    required AuthUserSession session,
    required String incidentId,
  }) async {
    OperationsAuthorizationGuard.ensureOperationalMember(session);
    if (_currentUserId == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Authentication required.',
      );
    }

    try {
      final response = await _invokeRpc('get_incident_operational_detail', {
        'p_incident_id': incidentId,
      }).timeout(requestTimeout);

      if (response is! Map<String, dynamic>) {
        throw const IncidentOperationsException(
          kind: OperationsFailureKind.serverError,
          message: 'Unexpected response loading incident details.',
        );
      }

      final incidentJson = response['incident'] as Map<String, dynamic>?;
      final incident = incidentJson == null
          ? null
          : OperationalIncident.tryFromRpcJson(incidentJson);
      if (incident == null) {
        throw const IncidentOperationsException(
          kind: OperationsFailureKind.notFound,
          message: 'Waste incident could not be found.',
        );
      }

      final history = (response['history'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(IncidentStatusHistoryEntry.tryFromJson)
          .whereType<IncidentStatusHistoryEntry>()
          .toList(growable: false);

      final teams = (response['eligible_teams'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CollectionTeamOption.tryFromJson)
          .whereType<CollectionTeamOption>()
          .toList(growable: false);

      final evidencePaths =
          (response['evidence_paths'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toList(growable: false);

      final descriptions =
          (response['descriptions'] as List<dynamic>? ?? const [])
              .whereType<String>()
              .toList(growable: false);

      return OperationalIncidentDetail(
        incident: incident,
        history: List<IncidentStatusHistoryEntry>.unmodifiable(history),
        eligibleTeams: List<CollectionTeamOption>.unmodifiable(teams),
        evidencePaths: List<String>.unmodifiable(evidencePaths),
        descriptions: List<String>.unmodifiable(descriptions),
      );
    } on IncidentOperationsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Unable to load incident details.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Timed out loading incident details.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  @override
  Future<List<CollectionTeamOption>> fetchEligibleTeams({
    required AuthUserSession session,
    String? authorityId,
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    final supabase = client;
    if (supabase == null) return const [];

    try {
      var query = supabase
          .from('collection_teams')
          .select('id, name, authority_id, ward_id, vehicle_code, is_active')
          .eq('is_active', true);
      if (authorityId != null && authorityId.trim().isNotEmpty) {
        query = query.eq('authority_id', authorityId.trim());
      }
      final rows = await query.order('name').timeout(requestTimeout);
      return (rows as List<dynamic>)
          .whereType<Map<String, dynamic>>()
          .map(CollectionTeamOption.tryFromJson)
          .whereType<CollectionTeamOption>()
          .toList(growable: false);
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Unable to load collection teams.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Timed out loading collection teams.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  @override
  Future<OperationalIncident> assignTeam({
    required AuthUserSession session,
    required String incidentId,
    required CollectionTeamOption team,
    String? note,
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    if (_currentUserId == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Authentication required.',
      );
    }

    try {
      await _invokeRpc('assign_incident_team', {
        'p_incident_id': incidentId,
        'p_team_id': team.id,
        'p_note': note?.trim().isEmpty ?? true ? null : note!.trim(),
      }).timeout(requestTimeout);

      _changes.value++;
      final detail = await fetchIncidentDetail(
        session: session,
        incidentId: incidentId,
      );
      return detail.incident;
    } on IncidentOperationsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Failed to assign collection team.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Timed out assigning collection team.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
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
            'Incidents can only become Resolved through authority verification of submitted cleanup proof.',
      );
    }
    if (_currentUserId == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Authentication required.',
      );
    }

    try {
      await _invokeRpc('transition_incident_status', {
        'p_incident_id': incidentId,
        'p_to_status': nextStatus.apiKey,
        'p_note': note?.trim().isEmpty ?? true ? null : note!.trim(),
        'p_verification_storage_path': null,
      }).timeout(requestTimeout);

      _changes.value++;
      final detail = await fetchIncidentDetail(
        session: session,
        incidentId: incidentId,
      );
      return detail.incident;
    } on IncidentOperationsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Failed to update incident status.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Timed out updating incident status.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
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
    final uid = _currentUserId;
    if (uid == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Authentication required.',
      );
    }
    if (proofBytes.isEmpty) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.invalidInput,
        message: 'Please attach a cleanup proof photograph before submitting.',
      );
    }
    if (proofBytes.length > 5 * 1024 * 1024) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.invalidInput,
        message: 'Compressed proof photograph exceeds 5 MB upload limit.',
      );
    }

    try {
      final storagePath = await _uploadProofPhoto(
        userId: uid,
        incidentId: incidentId,
        bytes: proofBytes,
        fileName: fileName,
      );

      await _invokeRpc('submit_collection_completion', {
        'p_incident_id': incidentId,
        'p_verification_storage_path': storagePath,
        'p_note': note?.trim().isEmpty ?? true ? null : note!.trim(),
        'p_image_byte_size': proofBytes.length,
      }).timeout(requestTimeout);

      _changes.value++;
      final detail = await fetchIncidentDetail(
        session: session,
        incidentId: incidentId,
      );
      return detail.incident;
    } on IncidentOperationsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Failed to submit cleanup proof.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Timed out submitting cleanup proof.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  @override
  Future<OperationalIncident> verifyCleanup({
    required AuthUserSession session,
    required String incidentId,
    String? note,
  }) async {
    OperationsAuthorizationGuard.ensureAuthorityOrAdmin(session);
    if (_currentUserId == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Authentication required.',
      );
    }

    try {
      await _invokeRpc('verify_incident_resolution', {
        'p_incident_id': incidentId,
        'p_verification_note':
            note?.trim().isEmpty ?? true ? null : note!.trim(),
      }).timeout(requestTimeout);

      _changes.value++;
      final detail = await fetchIncidentDetail(
        session: session,
        incidentId: incidentId,
      );
      return detail.incident;
    } on IncidentOperationsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Failed to verify incident cleanup.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Timed out verifying cleanup resolution.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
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
        message: 'Please provide a clear rejection reason for the collection team.',
      );
    }
    if (_currentUserId == null) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Authentication required.',
      );
    }

    try {
      await _invokeRpc('reject_incident_resolution', {
        'p_incident_id': incidentId,
        'p_rejection_reason': reason,
      }).timeout(requestTimeout);

      _changes.value++;
      final detail = await fetchIncidentDetail(
        session: session,
        incidentId: incidentId,
      );
      return detail.incident;
    } on IncidentOperationsException {
      rethrow;
    } on PostgrestException catch (error) {
      throw _mapPostgrestError(error, 'Failed to reject cleanup proof.');
    } on TimeoutException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'Timed out rejecting cleanup proof.',
      );
    } on SocketException {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.offlineOrTimeout,
        message: 'No internet connection available.',
      );
    }
  }

  IncidentOperationsException _mapPostgrestError(
    PostgrestException error,
    String fallbackMessage,
  ) {
    final code = (error.code ?? '').trim().toUpperCase();
    final msg = error.message;
    final lower = msg.toLowerCase();

    if (code == '42501' ||
        lower.contains('not authorized') ||
        lower.contains('restricted') ||
        lower.contains('permission denied') ||
        lower.contains('self-verify') ||
        lower.contains('cannot resolve')) {
      return IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: msg.isNotEmpty ? msg : 'Unauthorized action.',
      );
    }
    if (code == 'PGRST202' || code == '42883') {
      return const IncidentOperationsException(
        kind: OperationsFailureKind.rpcNotDeployed,
        message:
            'Operational workflow RPCs (migration 0011_incident_operations_and_rejection_workflow.sql) are not yet deployed in Supabase.',
      );
    }
    if (lower.contains('not found')) {
      return IncidentOperationsException(
        kind: OperationsFailureKind.notFound,
        message: msg,
      );
    }
    if (lower.contains('already resolved') ||
        lower.contains('must be submitted') ||
        lower.contains('reassigned')) {
      return IncidentOperationsException(
        kind: OperationsFailureKind.conflict,
        message: msg,
      );
    }
    return IncidentOperationsException(
      kind: OperationsFailureKind.serverError,
      message: msg.isNotEmpty ? msg : fallbackMessage,
    );
  }
}
