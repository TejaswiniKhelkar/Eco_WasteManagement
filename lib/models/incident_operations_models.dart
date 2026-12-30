import 'package:flutter/foundation.dart';

import 'report_waste_models.dart';
import 'waste_report.dart';

/// Verification state of cleanup proof submitted for a canonical incident.
enum CleanupVerificationStatus {
  none('none', 'No Proof Submitted'),
  pending('pending', 'Pending Verification'),
  verified('verified', 'Verified Resolved'),
  rejected('rejected', 'Proof Rejected');

  const CleanupVerificationStatus(this.apiKey, this.label);

  final String apiKey;
  final String label;

  static CleanupVerificationStatus fromApiKey(String? raw) {
    for (final value in CleanupVerificationStatus.values) {
      if (value.apiKey == raw) return value;
    }
    return CleanupVerificationStatus.none;
  }
}

/// Active municipal collection team option eligible for incident dispatch.
@immutable
class CollectionTeamOption {
  const CollectionTeamOption({
    required this.id,
    required this.name,
    required this.authorityId,
    this.authorityName,
    this.wardId,
    this.vehicleCode,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String authorityId;
  final String? authorityName;
  final String? wardId;
  final String? vehicleCode;
  final bool isActive;

  static CollectionTeamOption? tryFromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final name = (json['name'] as String? ?? '').trim();
    final authorityId = (json['authority_id'] as String? ?? '').trim();
    if (id.isEmpty || name.isEmpty || authorityId.isEmpty) {
      return null;
    }
    return CollectionTeamOption(
      id: id,
      name: name,
      authorityId: authorityId,
      authorityName: (json['authority_name'] as String?)?.trim(),
      wardId: (json['ward_id'] as String?)?.trim(),
      vehicleCode: (json['vehicle_code'] as String?)?.trim(),
      isActive: json['is_active'] != false,
    );
  }
}

/// Chronological audit trail entry from `public.report_status_history`.
@immutable
class IncidentStatusHistoryEntry {
  const IncidentStatusHistoryEntry({
    required this.id,
    required this.incidentId,
    required this.toStatus,
    required this.createdAt,
    this.fromStatus,
    this.actorRoleLabel,
    this.note,
  });

  final String id;
  final String incidentId;
  final WasteReportStatus? fromStatus;
  final WasteReportStatus toStatus;
  final String? actorRoleLabel;
  final String? note;
  final DateTime createdAt;

  static IncidentStatusHistoryEntry? tryFromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String? ?? '').trim();
    final incidentId = (json['incident_id'] as String? ?? '').trim();
    final createdAt = DateTime.tryParse(json['created_at'] as String? ?? '');
    if (id.isEmpty || incidentId.isEmpty || createdAt == null) {
      return null;
    }
    final rawFrom = json['from_status'] as String?;
    return IncidentStatusHistoryEntry(
      id: id,
      incidentId: incidentId,
      fromStatus: rawFrom == null ? null : WasteReportStatus.fromApiKey(rawFrom),
      toStatus: WasteReportStatus.fromApiKey(json['to_status'] as String?),
      actorRoleLabel: _formatActorRole(json['actor_role'] as String?),
      note: (json['note'] as String?)?.trim(),
      createdAt: createdAt.toLocal(),
    );
  }

  static String? _formatActorRole(String? rawRole) {
    return switch (rawRole) {
      'municipal_authority' => 'Municipal Authority',
      'collection_team' => 'Collection Team',
      'admin' => 'Administrator',
      'citizen' => 'Citizen Reporter',
      _ => null,
    };
  }
}

/// Submitted cleanup evidence and authority verification/rejection state.
@immutable
class ResolutionProofRecord {
  const ResolutionProofRecord({
    required this.verificationStatus,
    this.proofImagePath,
    this.proofImageBytes,
    this.resolutionNotes,
    this.collectedAt,
    this.verifiedAt,
    this.rejectedAt,
    this.rejectionReason,
  });

  const ResolutionProofRecord.none()
      : verificationStatus = CleanupVerificationStatus.none,
        proofImagePath = null,
        proofImageBytes = null,
        resolutionNotes = null,
        collectedAt = null,
        verifiedAt = null,
        rejectedAt = null,
        rejectionReason = null;

  final CleanupVerificationStatus verificationStatus;
  final String? proofImagePath;
  final Uint8List? proofImageBytes;
  final String? resolutionNotes;
  final DateTime? collectedAt;
  final DateTime? verifiedAt;
  final DateTime? rejectedAt;
  final String? rejectionReason;

  bool get hasProofImage =>
      (proofImageBytes != null && proofImageBytes!.isNotEmpty) ||
      (proofImagePath != null && proofImagePath!.trim().isNotEmpty);

  bool get isPendingVerification =>
      verificationStatus == CleanupVerificationStatus.pending && hasProofImage;

  bool get isVerified =>
      verificationStatus == CleanupVerificationStatus.verified;

  bool get isRejected =>
      verificationStatus == CleanupVerificationStatus.rejected;
}

/// Canonical physical waste incident enriched for Municipal Authority and
/// Collection Team operations without exposing citizen PII.
@immutable
class OperationalIncident {
  const OperationalIncident({
    required this.incidentId,
    required this.category,
    required this.status,
    required this.reportCount,
    required this.priorityScore,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    required this.updatedAt,
    this.addressText,
    this.wardId,
    this.wardName,
    this.assignedAuthorityId,
    this.assignedAuthorityName,
    this.assignedTeamId,
    this.assignedTeamName,
    this.description = '',
    this.evidenceImagePath,
    this.evidenceImageBytes,
    this.resolvedAt,
    this.resolution = const ResolutionProofRecord.none(),
  });

  final String incidentId;
  final WasteCategory category;
  final WasteReportStatus status;
  final int reportCount;
  final int priorityScore;
  final double latitude;
  final double longitude;
  final String? addressText;
  final String? wardId;
  final String? wardName;
  final String? assignedAuthorityId;
  final String? assignedAuthorityName;
  final String? assignedTeamId;
  final String? assignedTeamName;
  final String description;
  final String? evidenceImagePath;
  final Uint8List? evidenceImageBytes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? resolvedAt;
  final ResolutionProofRecord resolution;

  bool get hasAssignedTeam =>
      assignedTeamId != null && assignedTeamId!.trim().isNotEmpty;

  bool get isVerifiedResolved =>
      status == WasteReportStatus.resolved && resolution.isVerified;

  bool get canSubmitOrResubmitProof =>
      !isVerifiedResolved && status != WasteReportStatus.resolved;

  bool get canAuthorityVerifyProof =>
      status != WasteReportStatus.resolved && resolution.isPendingVerification;

  bool get canAuthorityRejectProof =>
      status != WasteReportStatus.resolved && resolution.hasProofImage;

  String get displayLocation {
    final addr = addressText?.trim();
    if (addr != null && addr.isNotEmpty) return addr;
    final ward = wardName?.trim();
    if (ward != null && ward.isNotEmpty) return ward;
    return '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';
  }

  /// Projects this canonical incident into a privacy-safe [WasteReport] so
  /// the existing [MapScreen] (`focusedReport`) can center directly on it.
  WasteReport toFocusedMapReport() {
    return WasteReport(
      id: incidentId,
      incidentId: incidentId,
      category: category,
      description: description,
      latitude: latitude,
      longitude: longitude,
      reportedAt: createdAt,
      status: status,
      imagePath: evidenceImagePath,
      imageBytes: evidenceImageBytes,
      locationLabel: displayLocation,
      areaId: wardId,
      updatedAt: updatedAt,
    );
  }

  OperationalIncident copyWith({
    WasteReportStatus? status,
    int? reportCount,
    int? priorityScore,
    String? assignedAuthorityId,
    String? assignedAuthorityName,
    String? assignedTeamId,
    String? assignedTeamName,
    DateTime? updatedAt,
    DateTime? resolvedAt,
    bool clearResolvedAt = false,
    ResolutionProofRecord? resolution,
  }) {
    return OperationalIncident(
      incidentId: incidentId,
      category: category,
      status: status ?? this.status,
      reportCount: reportCount ?? this.reportCount,
      priorityScore: priorityScore ?? this.priorityScore,
      latitude: latitude,
      longitude: longitude,
      addressText: addressText,
      wardId: wardId,
      wardName: wardName,
      assignedAuthorityId: assignedAuthorityId ?? this.assignedAuthorityId,
      assignedAuthorityName:
          assignedAuthorityName ?? this.assignedAuthorityName,
      assignedTeamId: assignedTeamId ?? this.assignedTeamId,
      assignedTeamName: assignedTeamName ?? this.assignedTeamName,
      description: description,
      evidenceImagePath: evidenceImagePath,
      evidenceImageBytes: evidenceImageBytes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      resolvedAt: clearResolvedAt ? null : (resolvedAt ?? this.resolvedAt),
      resolution: resolution ?? this.resolution,
    );
  }

  static OperationalIncident? tryFromRpcJson(Map<String, dynamic> json) {
    final id = (json['incident_id'] as String? ?? '').trim();
    final lat = (json['latitude'] as num?)?.toDouble();
    final lon = (json['longitude'] as num?)?.toDouble();
    final createdAt = DateTime.tryParse(json['created_at'] as String? ?? '');
    final updatedAt = DateTime.tryParse(json['updated_at'] as String? ?? '');
    if (id.isEmpty ||
        lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        createdAt == null) {
      return null;
    }

    final verificationStatus = CleanupVerificationStatus.fromApiKey(
      json['verification_status'] as String?,
    );

    return OperationalIncident(
      incidentId: id,
      category: WasteCategory.values.firstWhere(
        (c) => c.apiKey == json['primary_category'] as String?,
        orElse: () => WasteCategory.other,
      ),
      status: WasteReportStatus.fromApiKey(json['status'] as String?),
      reportCount: ((json['report_count'] as num?)?.toInt() ?? 1).clamp(1, 999999),
      priorityScore: ((json['priority_score'] as num?)?.toInt() ?? 1).clamp(0, 999999),
      latitude: lat,
      longitude: lon,
      addressText: (json['address_text'] as String?)?.trim(),
      wardId: (json['ward_id'] as String?)?.trim(),
      wardName: (json['ward_name'] as String?)?.trim(),
      assignedAuthorityId: (json['assigned_authority_id'] as String?)?.trim(),
      assignedAuthorityName:
          (json['assigned_authority_name'] as String?)?.trim(),
      assignedTeamId: (json['assigned_team_id'] as String?)?.trim(),
      assignedTeamName: (json['assigned_team_name'] as String?)?.trim(),
      description: (json['latest_description'] as String? ?? '').trim(),
      evidenceImagePath: (json['evidence_storage_path'] as String?)?.trim(),
      createdAt: createdAt.toLocal(),
      updatedAt: (updatedAt ?? createdAt).toLocal(),
      resolvedAt:
          DateTime.tryParse(json['resolved_at'] as String? ?? '')?.toLocal(),
      resolution: ResolutionProofRecord(
        verificationStatus: verificationStatus,
        proofImagePath: (json['proof_storage_path'] as String?)?.trim(),
        resolutionNotes: (json['resolution_notes'] as String?)?.trim(),
        collectedAt:
            DateTime.tryParse(json['collected_at'] as String? ?? '')?.toLocal(),
        verifiedAt:
            DateTime.tryParse(json['verified_at'] as String? ?? '')?.toLocal(),
        rejectedAt:
            DateTime.tryParse(json['rejected_at'] as String? ?? '')?.toLocal(),
        rejectionReason: (json['rejection_reason'] as String?)?.trim(),
      ),
    );
  }
}

/// Compact ward rollup shown inside the Municipal Authority Operations Dashboard.
@immutable
class AuthorityWardOverview {
  const AuthorityWardOverview({
    required this.wardKey,
    required this.wardName,
    required this.totalIncidents,
    required this.activeIncidents,
    required this.unassignedIncidents,
    required this.verifiedResolvedIncidents,
    this.wardId,
  });

  final String wardKey;
  final String? wardId;
  final String wardName;
  final int totalIncidents;
  final int activeIncidents;
  final int unassignedIncidents;
  final int verifiedResolvedIncidents;
}

/// Summary metrics derived strictly from authorized jurisdiction incidents.
@immutable
class AuthorityOperationsSummary {
  const AuthorityOperationsSummary({
    required this.totalIncidents,
    required this.submittedCount,
    required this.underReviewCount,
    required this.inProgressCount,
    required this.verifiedResolvedCount,
    required this.unassignedCount,
    required this.pendingVerificationCount,
    required this.wardOverviews,
  });

  final int totalIncidents;
  final int submittedCount;
  final int underReviewCount;
  final int inProgressCount;
  final int verifiedResolvedCount;
  final int unassignedCount;
  final int pendingVerificationCount;
  final List<AuthorityWardOverview> wardOverviews;

  factory AuthorityOperationsSummary.fromIncidents(
    List<OperationalIncident> incidents,
  ) {
    var submitted = 0;
    var underReview = 0;
    var inProgress = 0;
    var verifiedResolved = 0;
    var unassigned = 0;
    var pendingProof = 0;

    final wardBuckets = <String, _WardBucket>{};

    for (final inc in incidents) {
      switch (inc.status) {
        case WasteReportStatus.submitted:
          submitted++;
        case WasteReportStatus.underReview:
          underReview++;
        case WasteReportStatus.inProgress:
          inProgress++;
        case WasteReportStatus.resolved:
          if (inc.resolution.isVerified) verifiedResolved++;
      }
      if (!inc.hasAssignedTeam) unassigned++;
      if (inc.canAuthorityVerifyProof) pendingProof++;

      final key = inc.wardId ?? '__unassigned__';
      final name = (inc.wardName != null && inc.wardName!.isNotEmpty)
          ? inc.wardName!
          : 'Unassigned Ward';
      final bucket = wardBuckets.putIfAbsent(
        key,
        () => _WardBucket(wardKey: key, wardId: inc.wardId, wardName: name),
      );
      bucket.total++;
      if (inc.status != WasteReportStatus.resolved) bucket.active++;
      if (!inc.hasAssignedTeam) bucket.unassigned++;
      if (inc.isVerifiedResolved) bucket.verifiedResolved++;
    }

    final wards = wardBuckets.values
        .map(
          (b) => AuthorityWardOverview(
            wardKey: b.wardKey,
            wardId: b.wardId,
            wardName: b.wardName,
            totalIncidents: b.total,
            activeIncidents: b.active,
            unassignedIncidents: b.unassigned,
            verifiedResolvedIncidents: b.verifiedResolved,
          ),
        )
        .toList()
      ..sort((a, b) => b.activeIncidents.compareTo(a.activeIncidents));

    return AuthorityOperationsSummary(
      totalIncidents: incidents.length,
      submittedCount: submitted,
      underReviewCount: underReview,
      inProgressCount: inProgress,
      verifiedResolvedCount: verifiedResolved,
      unassignedCount: unassigned,
      pendingVerificationCount: pendingProof,
      wardOverviews: List<AuthorityWardOverview>.unmodifiable(wards),
    );
  }
}

class _WardBucket {
  _WardBucket({
    required this.wardKey,
    required this.wardId,
    required this.wardName,
  });

  final String wardKey;
  final String? wardId;
  final String wardName;
  int total = 0;
  int active = 0;
  int unassigned = 0;
  int verifiedResolved = 0;
}

/// Complete incident detail payload including status audit history, evidence
/// attachments, and eligible dispatch teams.
@immutable
class OperationalIncidentDetail {
  const OperationalIncidentDetail({
    required this.incident,
    required this.history,
    required this.eligibleTeams,
    required this.evidencePaths,
    required this.descriptions,
  });

  final OperationalIncident incident;
  final List<IncidentStatusHistoryEntry> history;
  final List<CollectionTeamOption> eligibleTeams;
  final List<String> evidencePaths;
  final List<String> descriptions;
}

enum OperationsFailureKind {
  unauthorized,
  invalidInput,
  notFound,
  conflict,
  rpcNotDeployed,
  offlineOrTimeout,
  serverError,
}

class IncidentOperationsException implements Exception {
  const IncidentOperationsException({
    required this.kind,
    required this.message,
  });

  final OperationsFailureKind kind;
  final String message;

  @override
  String toString() => message;
}
