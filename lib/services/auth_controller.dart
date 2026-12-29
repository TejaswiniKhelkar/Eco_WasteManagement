import 'dart:async';

import 'package:flutter/foundation.dart';

import 'auth_service.dart';

/// Coordinates authentication lifecycle, session restoration, profile/role
/// verification, and RBAC routing state across EcoCycle.
class AuthController extends ChangeNotifier {
  AuthController({
    required AuthService authService,
  }) : this._(authService);

  AuthController._(this._authService);

  final AuthService _authService;

  StreamSubscription<AuthSessionEvent>? _authSub;
  AuthLifecycleState _state = AuthLifecycleState.initializing;
  AuthUserSession? _session;
  String? _statusMessage;
  bool _isBusy = false;
  bool _disposed = false;
  int _loadSequence = 0;

  AuthLifecycleState get state => _state;
  AuthUserSession? get session => _session;
  String? get statusMessage => _statusMessage;
  bool get isBusy => _isBusy;

  AppUserRole? get primaryRole => _session?.primaryRole;

  /// Initializes session restoration and subscribes to auth state events.
  Future<void> initialize() async {
    _authSub ??= _authService.authStateChanges.listen(_onAuthEvent);

    if (!_authService.isSignedIn) {
      _setState(AuthLifecycleState.unauthenticated);
      return;
    }

    if (_authService.hasExpiredSession) {
      await _authService.signOut();
      _session = null;
      _setState(
        AuthLifecycleState.sessionExpired,
        message: 'Your previous session expired. Please sign in again.',
      );
      return;
    }

    await reloadProfileAndAuthorization();
  }

  void _onAuthEvent(AuthSessionEvent event) {
    if (_disposed) return;

    if (event.isExpired) {
      _loadSequence++;
      _session = null;
      _setState(
        AuthLifecycleState.sessionExpired,
        message: 'Your session has expired. Please sign in again.',
      );
      return;
    }

    switch (event.kind) {
      case AuthChangeKind.signedOut:
        _loadSequence++;
        _session = null;
        if (_state != AuthLifecycleState.sessionExpired) {
          _setState(AuthLifecycleState.unauthenticated);
        }
      case AuthChangeKind.initialSession:
      case AuthChangeKind.signedIn:
      case AuthChangeKind.tokenRefreshed:
      case AuthChangeKind.userUpdated:
        if (event.userId != null) {
          reloadProfileAndAuthorization();
        } else {
          _loadSequence++;
          _session = null;
          _setState(AuthLifecycleState.unauthenticated);
        }
    }
  }

  /// Fetches current user profile and backend-issued roles/assignments.
  Future<void> reloadProfileAndAuthorization() async {
    if (!_authService.isSignedIn || _authService.currentUserId == null) {
      _session = null;
      _setState(AuthLifecycleState.unauthenticated);
      return;
    }

    if (_authService.hasExpiredSession) {
      await _authService.signOut();
      _session = null;
      _setState(
        AuthLifecycleState.sessionExpired,
        message: 'Your session has expired. Please sign in again.',
      );
      return;
    }

    final requestId = ++_loadSequence;
    _setState(AuthLifecycleState.profileLoading);

    try {
      final profile = await _authService.fetchCurrentProfile();
      if (_disposed || requestId != _loadSequence) return;

      if (profile == null) {
        _session = null;
        _setState(
          AuthLifecycleState.profileUnavailable,
          message:
              'Your account profile is unavailable. Please retry or contact support.',
        );
        return;
      }

      final roles = await _authService.fetchCurrentRoles();
      if (_disposed || requestId != _loadSequence) return;

      List<AuthorityMembership> authorityMemberships = const [];
      List<TeamMembership> teamMemberships = const [];

      if (roles.contains(AppUserRole.municipalAuthority) ||
          roles.contains(AppUserRole.admin)) {
        authorityMemberships = await _authService.fetchAuthorityMemberships();
        if (_disposed || requestId != _loadSequence) return;
      }

      if (roles.contains(AppUserRole.collectionTeam) ||
          roles.contains(AppUserRole.admin)) {
        teamMemberships = await _authService.fetchTeamMemberships();
        if (_disposed || requestId != _loadSequence) return;
      }

      final candidate = AuthUserSession(
        userId: profile.id,
        email: profile.email ?? _authService.currentUserEmail,
        profile: profile,
        roles: roles,
        authorityMemberships: authorityMemberships,
        teamMemberships: teamMemberships,
      );

      final authError = candidate.resolveAuthorizationError();
      _session = candidate;

      if (authError != null) {
        _setState(
          AuthLifecycleState.unauthorizedRole,
          message: authError,
        );
        return;
      }

      _setState(AuthLifecycleState.authenticated);
    } on AuthServiceException catch (error) {
      if (_disposed || requestId != _loadSequence) return;
      if (error.kind == AuthFailureKind.sessionExpired) {
        _session = null;
        _setState(
          AuthLifecycleState.sessionExpired,
          message: error.message,
        );
        return;
      }
      _setState(
        AuthLifecycleState.profileUnavailable,
        message: error.message,
      );
    } catch (_) {
      if (_disposed || requestId != _loadSequence) return;
      _setState(
        AuthLifecycleState.profileUnavailable,
        message: 'Unable to load profile and authorization status.',
      );
    }
  }

  /// Signs in with email/password and verifies profile + backend role.
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    _isBusy = true;
    _statusMessage = null;
    notifyListeners();

    try {
      await _authService.signInWithPassword(
        email: email,
        password: password,
      );
      if (!_disposed &&
          _authService.isSignedIn &&
          _state != AuthLifecycleState.profileLoading &&
          _session?.userId != _authService.currentUserId) {
        await reloadProfileAndAuthorization();
      }
    } on AuthServiceException catch (error) {
      _statusMessage = error.message;
      rethrow;
    } finally {
      if (!_disposed) {
        _isBusy = false;
        notifyListeners();
      }
    }
  }

  /// Registers a new Citizen account; privileged roles are never sent from client.
  Future<SignUpResult> registerCitizen({
    required String fullName,
    required String email,
    required String password,
    String? phone,
  }) async {
    _isBusy = true;
    _statusMessage = null;
    notifyListeners();

    try {
      final result = await _authService.signUp(
        email: email,
        password: password,
        fullName: fullName,
        phone: phone,
      );
      if (!result.requiresEmailVerification &&
          !_disposed &&
          _authService.isSignedIn) {
        await reloadProfileAndAuthorization();
      }
      return result;
    } on AuthServiceException catch (error) {
      _statusMessage = error.message;
      rethrow;
    } finally {
      if (!_disposed) {
        _isBusy = false;
        notifyListeners();
      }
    }
  }

  /// Updates only user-editable profile fields (`fullName`, `phone`).
  Future<UserProfile> updateProfile({
    required String fullName,
    String? phone,
  }) async {
    final current = _session;
    if (current == null) {
      throw const AuthServiceException(
        kind: AuthFailureKind.sessionExpired,
        message: 'Your session has expired. Please sign in again.',
      );
    }

    final updated = await _authService.updateCurrentProfile(
      fullName: fullName,
      phone: phone,
    );
    _session = AuthUserSession(
      userId: current.userId,
      email: current.email,
      profile: updated,
      roles: current.roles,
      authorityMemberships: current.authorityMemberships,
      teamMemberships: current.teamMemberships,
    );
    notifyListeners();
    return updated;
  }

  Future<void> signOut() async {
    _isBusy = true;
    notifyListeners();
    try {
      _loadSequence++;
      await _authService.signOut();
      _session = null;
      _setState(AuthLifecycleState.unauthenticated);
    } finally {
      if (!_disposed) {
        _isBusy = false;
        notifyListeners();
      }
    }
  }

  void _setState(AuthLifecycleState next, {String? message}) {
    if (_disposed) return;
    _state = next;
    _statusMessage = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _authSub?.cancel();
    super.dispose();
  }
}
