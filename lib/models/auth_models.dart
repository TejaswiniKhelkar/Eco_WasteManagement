import 'package:flutter/foundation.dart';

/// Application roles aligned with `public.app_role` in PostgreSQL.
enum AppUserRole {
  citizen('citizen', 'Citizen'),
  municipalAuthority('municipal_authority', 'Municipal Authority'),
  collectionTeam('collection_team', 'Collection Team'),
  admin('admin', 'Founder / Super Admin');

  const AppUserRole(this.apiKey, this.label);

  final String apiKey;
  final String label;

  static AppUserRole? tryFromApiKey(String? raw) {
    for (final role in AppUserRole.values) {
      if (role.apiKey == raw) return role;
    }
    return null;
  }

  static AppUserRole fromApiKey(String? raw) {
    return tryFromApiKey(raw) ?? AppUserRole.citizen;
  }
}

/// Lifecycle state for authenticated session & role verification flow.
enum AuthLifecycleState {
  initializing,
  unauthenticated,
  profileLoading,
  authenticated,
  sessionExpired,
  profileUnavailable,
  unauthorizedRole,
}

/// Raw auth session event emitted by [AuthService.authStateChanges].
enum AuthChangeKind {
  initialSession,
  signedIn,
  signedOut,
  tokenRefreshed,
  userUpdated,
}

@immutable
class AuthSessionEvent {
  const AuthSessionEvent({
    required this.kind,
    this.userId,
    this.email,
    this.isExpired = false,
  });

  final AuthChangeKind kind;
  final String? userId;
  final String? email;
  final bool isExpired;
}

/// User profile mapped from `public.profiles`.
@immutable
class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    this.email,
    this.phone,
    this.defaultWardId,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String fullName;
  final String? email;
  final String? phone;
  final String? defaultWardId;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get displayName {
    final trimmed = fullName.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final mail = email?.trim() ?? '';
    if (mail.contains('@')) return mail.split('@').first;
    return 'EcoCycle User';
  }

  UserProfile copyWith({
    String? fullName,
    String? email,
    String? phone,
    bool clearPhone = false,
    String? defaultWardId,
    bool? isActive,
    DateTime? updatedAt,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phone: clearPhone ? null : (phone ?? this.phone),
      defaultWardId: defaultWardId ?? this.defaultWardId,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory UserProfile.fromJson(
    Map<String, dynamic> json, {
    String? email,
  }) {
    return UserProfile(
      id: json['id'] as String? ?? '',
      fullName: json['full_name'] as String? ?? '',
      email: email ?? json['email'] as String?,
      phone: json['phone'] as String?,
      defaultWardId: json['default_ward_id'] as String?,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
    );
  }
}

/// Authority assignment mapped from `public.authority_staff` + `public.authorities`.
@immutable
class AuthorityMembership {
  const AuthorityMembership({
    required this.authorityId,
    this.authorityName,
    this.isActive = true,
  });

  final String authorityId;
  final String? authorityName;
  final bool isActive;

  factory AuthorityMembership.fromJson(Map<String, dynamic> json) {
    final nested = json['authorities'] as Map<String, dynamic>?;
    return AuthorityMembership(
      authorityId: json['authority_id'] as String? ?? '',
      authorityName: nested?['name'] as String?,
      isActive: nested?['is_active'] as bool? ?? true,
    );
  }
}

/// Collection team assignment mapped from `public.team_members` + `public.collection_teams`.
@immutable
class TeamMembership {
  const TeamMembership({
    required this.teamId,
    this.teamName,
    this.authorityId,
    this.isLead = false,
    this.isActive = true,
  });

  final String teamId;
  final String? teamName;
  final String? authorityId;
  final bool isLead;
  final bool isActive;

  factory TeamMembership.fromJson(Map<String, dynamic> json) {
    final nested = json['collection_teams'] as Map<String, dynamic>?;
    return TeamMembership(
      teamId: json['team_id'] as String? ?? '',
      teamName: nested?['name'] as String?,
      authorityId: nested?['authority_id'] as String?,
      isLead: json['is_lead'] as bool? ?? false,
      isActive: nested?['is_active'] as bool? ?? true,
    );
  }
}

/// Verified backend session snapshot combining profile, roles, and operational links.
@immutable
class AuthUserSession {
  const AuthUserSession({
    required this.userId,
    required this.profile,
    required this.roles,
    this.email,
    this.authorityMemberships = const [],
    this.teamMemberships = const [],
  });

  final String userId;
  final String? email;
  final UserProfile profile;
  final List<AppUserRole> roles;
  final List<AuthorityMembership> authorityMemberships;
  final List<TeamMembership> teamMemberships;

  bool get isCitizen => roles.contains(AppUserRole.citizen);
  bool get isMunicipalAuthority =>
      roles.contains(AppUserRole.municipalAuthority);
  bool get isCollectionTeam => roles.contains(AppUserRole.collectionTeam);
  bool get isSuperAdmin => roles.contains(AppUserRole.admin);

  List<AuthorityMembership> get activeAuthorities =>
      authorityMemberships.where((a) => a.isActive).toList(growable: false);

  List<TeamMembership> get activeTeams =>
      teamMemberships.where((t) => t.isActive).toList(growable: false);

  /// Highest-precedence role from server-issued `user_roles`.
  AppUserRole? get primaryRole {
    if (isSuperAdmin) return AppUserRole.admin;
    if (isMunicipalAuthority) return AppUserRole.municipalAuthority;
    if (isCollectionTeam) return AppUserRole.collectionTeam;
    if (isCitizen) return AppUserRole.citizen;
    return null;
  }

  /// Validates that privileged roles carry active operational assignments and
  /// an active user profile.
  String? resolveAuthorizationError() {
    if (!profile.isActive) {
      return 'This account has been deactivated. Contact an EcoCycle administrator.';
    }
    if (roles.isEmpty) {
      return 'No verified application role is assigned to this account.';
    }
    final role = primaryRole;
    if (role == AppUserRole.municipalAuthority && activeAuthorities.isEmpty) {
      return 'Your Municipal Authority role is not linked to an active registered authority.';
    }
    if (role == AppUserRole.collectionTeam && activeTeams.isEmpty) {
      return 'Your Collection Team role is not assigned to an active collection team.';
    }
    return null;
  }
}

/// Outcome of citizen account registration.
enum SignUpStatus {
  signedIn,
  emailVerificationRequired,
}

@immutable
class SignUpResult {
  const SignUpResult({
    required this.status,
    this.email,
  });

  final SignUpStatus status;
  final String? email;

  bool get requiresEmailVerification =>
      status == SignUpStatus.emailVerificationRequired;
}
