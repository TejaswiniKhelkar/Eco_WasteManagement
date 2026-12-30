import 'package:flutter/foundation.dart';

import '../models/auth_models.dart';
import '../models/incident_operations_models.dart';
import '../models/waste_report.dart';

/// Abstraction covering Municipal Authority and Collection Team operational
/// workflows: jurisdiction incident inspection, team dispatch, status updates,
/// cleanup proof submission, and authority verification/rejection.
abstract interface class IncidentOperationsService {
  ValueListenable<int> get changes;

  Future<List<OperationalIncident>> fetchAuthorityIncidents({
    required AuthUserSession session,
    String? wardId,
    WasteReportStatus? statusFilter,
    bool onlyUnassignedTeam = false,
    String searchQuery = '',
  });

  Future<List<OperationalIncident>> fetchTeamIncidents({
    required AuthUserSession session,
    WasteReportStatus? statusFilter,
    String searchQuery = '',
  });

  Future<OperationalIncidentDetail> fetchIncidentDetail({
    required AuthUserSession session,
    required String incidentId,
  });

  Future<List<CollectionTeamOption>> fetchEligibleTeams({
    required AuthUserSession session,
    String? authorityId,
  });

  Future<OperationalIncident> assignTeam({
    required AuthUserSession session,
    required String incidentId,
    required CollectionTeamOption team,
    String? note,
  });

  Future<OperationalIncident> transitionStatus({
    required AuthUserSession session,
    required String incidentId,
    required WasteReportStatus nextStatus,
    String? note,
  });

  Future<OperationalIncident> submitCleanupProof({
    required AuthUserSession session,
    required String incidentId,
    required Uint8List proofBytes,
    required String fileName,
    String? note,
  });

  Future<OperationalIncident> verifyCleanup({
    required AuthUserSession session,
    required String incidentId,
    String? note,
  });

  Future<OperationalIncident> rejectCleanupProof({
    required AuthUserSession session,
    required String incidentId,
    required String rejectionReason,
  });
}

/// Shared role/session validation helpers mirroring backend `42501` guards.
abstract final class OperationsAuthorizationGuard {
  static void ensureAuthorityOrAdmin(AuthUserSession session) {
    final authErr = session.resolveAuthorizationError();
    if (authErr != null) {
      throw IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: authErr,
      );
    }
    if (!session.isSuperAdmin && !session.isMunicipalAuthority) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message:
            'Only authorized Municipal Authorities or Administrators can manage ward incidents.',
      );
    }
  }

  static void ensureTeamOrAdmin(AuthUserSession session) {
    final authErr = session.resolveAuthorizationError();
    if (authErr != null) {
      throw IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: authErr,
      );
    }
    if (!session.isSuperAdmin && !session.isCollectionTeam) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message:
            'Only authorized Collection Teams or Administrators can access collection tasks.',
      );
    }
  }

  static void ensureOperationalMember(AuthUserSession session) {
    final authErr = session.resolveAuthorizationError();
    if (authErr != null) {
      throw IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: authErr,
      );
    }
    if (!session.isSuperAdmin &&
        !session.isMunicipalAuthority &&
        !session.isCollectionTeam) {
      throw const IncidentOperationsException(
        kind: OperationsFailureKind.unauthorized,
        message: 'Operational incident access is restricted to staff and teams.',
      );
    }
  }
}
