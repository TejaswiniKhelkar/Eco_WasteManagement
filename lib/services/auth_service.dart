import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/auth_models.dart';

export '../models/auth_models.dart';

/// User-safe authentication and authorization error codes.
enum AuthFailureKind {
  invalidCredentials,
  emailAlreadyRegistered,
  emailNotConfirmed,
  weakPassword,
  rateLimited,
  networkError,
  sessionExpired,
  profileUnavailable,
  unknown,
}

/// Sanitized exception thrown by [AuthService] implementations.
class AuthServiceException implements Exception {
  const AuthServiceException({
    required this.kind,
    required this.message,
  });

  final AuthFailureKind kind;
  final String message;

  @override
  String toString() => message;
}

/// Authentication, session, profile, and role-lookup abstraction for EcoCycle.
abstract interface class AuthService {
  String? get currentUserId;
  String? get currentUserEmail;
  bool get isSignedIn;
  bool get hasExpiredSession;

  Stream<AuthSessionEvent> get authStateChanges;

  Future<void> signInWithPassword({
    required String email,
    required String password,
  });

  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  });

  Future<void> signOut();

  Future<List<AppUserRole>> fetchCurrentRoles();

  Future<UserProfile?> fetchCurrentProfile();

  Future<UserProfile> updateCurrentProfile({
    required String fullName,
    String? phone,
  });

  Future<List<AuthorityMembership>> fetchAuthorityMemberships();

  Future<List<TeamMembership>> fetchTeamMemberships();
}

/// Supabase Auth-backed implementation of [AuthService].
class SupabaseAuthService implements AuthService {
  const SupabaseAuthService({
    required this.client,
  });

  final SupabaseClient client;

  @override
  String? get currentUserId => client.auth.currentUser?.id;

  @override
  String? get currentUserEmail => client.auth.currentUser?.email;

  @override
  bool get isSignedIn => client.auth.currentUser != null;

  @override
  bool get hasExpiredSession {
    final session = client.auth.currentSession;
    return session != null && session.isExpired;
  }

  @override
  Stream<AuthSessionEvent> get authStateChanges =>
      client.auth.onAuthStateChange.map((state) {
        final kind = switch (state.event) {
          AuthChangeEvent.initialSession => AuthChangeKind.initialSession,
          AuthChangeEvent.signedIn => AuthChangeKind.signedIn,
          AuthChangeEvent.signedOut => AuthChangeKind.signedOut,
          AuthChangeEvent.tokenRefreshed => AuthChangeKind.tokenRefreshed,
          AuthChangeEvent.userUpdated => AuthChangeKind.userUpdated,
          _ => state.session != null
              ? AuthChangeKind.signedIn
              : AuthChangeKind.signedOut,
        };

        final session = state.session;
        return AuthSessionEvent(
          kind: kind,
          userId: session?.user.id,
          email: session?.user.email,
          isExpired: session != null && session.isExpired,
        );
      });

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    try {
      await client.auth
          .signInWithPassword(
            email: email.trim(),
            password: password,
          )
          .timeout(const Duration(seconds: 15));
    } on AuthException catch (error) {
      throw _mapAuthException(error);
    } on TimeoutException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Sign-in request timed out. Check your connection and retry.',
      );
    } on SocketException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Internet unavailable. Connect to the network to sign in.',
      );
    } catch (_) {
      throw const AuthServiceException(
        kind: AuthFailureKind.unknown,
        message: 'Unable to sign in right now. Please try again.',
      );
    }
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    final cleanEmail = email.trim();
    final cleanName = fullName.trim();
    final cleanPhone = phone?.trim();

    try {
      // Never pass any role field from the client; backend trigger handles
      // assigning the 'citizen' role securely.
      final metadata = <String, dynamic>{
        'full_name': cleanName,
        if (cleanPhone != null && cleanPhone.isNotEmpty) 'phone': cleanPhone,
      };

      final response = await client.auth
          .signUp(
            email: cleanEmail,
            password: password,
            data: metadata,
          )
          .timeout(const Duration(seconds: 15));

      final user = response.user;
      // Supabase returns obfuscated user with empty identities when email
      // confirmation is enabled and the address is already registered.
      if (user != null &&
          user.identities != null &&
          user.identities!.isEmpty) {
        throw const AuthServiceException(
          kind: AuthFailureKind.emailAlreadyRegistered,
          message:
              'An account with this email already exists. Please sign in instead.',
        );
      }

      if (response.session == null) {
        return SignUpResult(
          status: SignUpStatus.emailVerificationRequired,
          email: cleanEmail,
        );
      }

      return SignUpResult(
        status: SignUpStatus.signedIn,
        email: cleanEmail,
      );
    } on AuthServiceException {
      rethrow;
    } on AuthException catch (error) {
      throw _mapAuthException(error);
    } on TimeoutException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message:
            'Registration timed out. Check your internet connection and retry.',
      );
    } on SocketException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Internet unavailable. Connect to create your account.',
      );
    } catch (_) {
      throw const AuthServiceException(
        kind: AuthFailureKind.unknown,
        message: 'Could not complete registration right now. Please try again.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await client.auth.signOut().timeout(const Duration(seconds: 10));
    } catch (_) {
      // Allow UI to transition cleanly even if remote revoke timed out.
    }
  }

  @override
  Future<List<AppUserRole>> fetchCurrentRoles() async {
    final userId = currentUserId;
    if (userId == null) return const [];

    try {
      final rows = await client
          .from('user_roles')
          .select('role')
          .eq('user_id', userId)
          .timeout(const Duration(seconds: 12));

      final roles = <AppUserRole>[];
      for (final row in rows) {
        final parsed = AppUserRole.tryFromApiKey(row['role'] as String?);
        if (parsed != null && !roles.contains(parsed)) {
          roles.add(parsed);
        }
      }
      return List.unmodifiable(roles);
    } on TimeoutException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Timed out verifying account roles.',
      );
    } on SocketException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Internet unavailable while verifying account roles.',
      );
    } catch (_) {
      throw const AuthServiceException(
        kind: AuthFailureKind.profileUnavailable,
        message: 'Unable to load account roles from server.',
      );
    }
  }

  @override
  Future<UserProfile?> fetchCurrentProfile() async {
    final userId = currentUserId;
    if (userId == null) return null;

    try {
      final row = await client
          .from('profiles')
          .select(
            'id, full_name, phone, default_ward_id, is_active, created_at, updated_at',
          )
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 12));

      if (row == null) return null;
      return UserProfile.fromJson(row, email: currentUserEmail);
    } on TimeoutException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Timed out loading your profile.',
      );
    } on SocketException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Internet unavailable while loading your profile.',
      );
    } catch (_) {
      throw const AuthServiceException(
        kind: AuthFailureKind.profileUnavailable,
        message: 'Unable to load your profile right now.',
      );
    }
  }

  @override
  Future<UserProfile> updateCurrentProfile({
    required String fullName,
    String? phone,
  }) async {
    final userId = currentUserId;
    if (userId == null) {
      throw const AuthServiceException(
        kind: AuthFailureKind.sessionExpired,
        message: 'Your session expired. Please sign in again.',
      );
    }

    final cleanName = fullName.trim();
    final cleanPhone = phone?.trim();

    try {
      // Only permitted self-service fields are sent; roles and is_active
      // remain strictly backend-controlled.
      final row = await client
          .from('profiles')
          .update({
            'full_name': cleanName,
            'phone':
                (cleanPhone != null && cleanPhone.isNotEmpty) ? cleanPhone : null,
          })
          .eq('id', userId)
          .select(
            'id, full_name, phone, default_ward_id, is_active, created_at, updated_at',
          )
          .single()
          .timeout(const Duration(seconds: 12));

      return UserProfile.fromJson(row, email: currentUserEmail);
    } on TimeoutException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Profile update timed out. Please retry.',
      );
    } on SocketException {
      throw const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Internet unavailable. Profile changes could not be saved.',
      );
    } catch (_) {
      throw const AuthServiceException(
        kind: AuthFailureKind.profileUnavailable,
        message: 'Unable to save profile changes right now.',
      );
    }
  }

  @override
  Future<List<AuthorityMembership>> fetchAuthorityMemberships() async {
    final userId = currentUserId;
    if (userId == null) return const [];

    try {
      final rows = await client
          .from('authority_staff')
          .select('authority_id, authorities(name, is_active)')
          .eq('user_id', userId)
          .timeout(const Duration(seconds: 12));

      return rows
          .map(AuthorityMembership.fromJson)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<List<TeamMembership>> fetchTeamMemberships() async {
    final userId = currentUserId;
    if (userId == null) return const [];

    try {
      final rows = await client
          .from('team_members')
          .select(
            'team_id, is_lead, collection_teams(name, authority_id, is_active)',
          )
          .eq('user_id', userId)
          .timeout(const Duration(seconds: 12));

      return rows.map(TeamMembership.fromJson).toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  static AuthServiceException _mapAuthException(AuthException error) {
    final lower = error.message.toLowerCase();
    if (lower.contains('invalid login') ||
        lower.contains('invalid credentials')) {
      return const AuthServiceException(
        kind: AuthFailureKind.invalidCredentials,
        message: 'Incorrect email or password. Please check and try again.',
      );
    }
    if (lower.contains('already registered') ||
        lower.contains('already exists') ||
        lower.contains('user already registered')) {
      return const AuthServiceException(
        kind: AuthFailureKind.emailAlreadyRegistered,
        message:
            'An account with this email already exists. Please sign in instead.',
      );
    }
    if (lower.contains('email not confirmed') ||
        lower.contains('not confirmed')) {
      return const AuthServiceException(
        kind: AuthFailureKind.emailNotConfirmed,
        message:
            'Please verify your email address from your inbox before signing in.',
      );
    }
    if (lower.contains('weak password') || lower.contains('password')) {
      return AuthServiceException(
        kind: AuthFailureKind.weakPassword,
        message: error.message,
      );
    }
    if (lower.contains('rate limit') || lower.contains('too many')) {
      return const AuthServiceException(
        kind: AuthFailureKind.rateLimited,
        message: 'Too many attempts. Please wait a moment and try again.',
      );
    }
    if (lower.contains('expired') || lower.contains('refresh_token')) {
      return const AuthServiceException(
        kind: AuthFailureKind.sessionExpired,
        message: 'Your session expired. Please sign in again.',
      );
    }
    return AuthServiceException(
      kind: AuthFailureKind.unknown,
      message: error.message,
    );
  }
}
