import 'dart:async';

import 'package:ecocycle/main.dart';
import 'package:ecocycle/models/report_waste_models.dart';
import 'package:ecocycle/screens/auth/auth_screen.dart';
import 'package:ecocycle/screens/auth/auth_status_screens.dart';
import 'package:ecocycle/services/auth_controller.dart';
import 'package:ecocycle/services/auth_service.dart';
import 'package:ecocycle/services/location_service.dart';
import 'package:ecocycle/services/waste_report_service.dart';
import 'package:ecocycle/utils/auth_validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthService implements AuthService {
  _FakeAuthService({
    this.initialUserId,
    this.initialEmail,
    this.expired = false,
    this.profile,
    this.roles = const [],
    this.authorities = const [],
    this.teams = const [],
    this.signInException,
    this.signUpOutcome,
    this.profileException,
  });

  String? initialUserId;
  String? initialEmail;
  bool expired;
  UserProfile? profile;
  List<AppUserRole> roles;
  List<AuthorityMembership> authorities;
  List<TeamMembership> teams;

  Object? signInException;
  Object? signUpException;
  SignUpResult? signUpOutcome;
  Object? profileException;
  Completer<void>? pendingSignIn;

  final StreamController<AuthSessionEvent> _controller =
      StreamController<AuthSessionEvent>.broadcast();

  String? lastRegisteredName;
  String? lastRegisteredEmail;
  String? lastRegisteredPhone;
  String? lastUpdatedName;
  String? lastUpdatedPhone;
  bool signOutCalled = false;

  @override
  String? get currentUserId => initialUserId;

  @override
  String? get currentUserEmail => initialEmail;

  @override
  bool get isSignedIn => initialUserId != null;

  @override
  bool get hasExpiredSession => isSignedIn && expired;

  @override
  Stream<AuthSessionEvent> get authStateChanges => _controller.stream;

  void emitEvent(AuthSessionEvent event) {
    if (event.kind == AuthChangeKind.signedOut) {
      initialUserId = null;
      initialEmail = null;
    } else if (event.userId != null) {
      initialUserId = event.userId;
      initialEmail = event.email ?? initialEmail;
      expired = event.isExpired;
    }
    _controller.add(event);
  }

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    if (pendingSignIn != null) {
      await pendingSignIn!.future;
    }
    if (signInException != null) {
      throw signInException!;
    }
    initialUserId = profile?.id ?? 'user-1';
    initialEmail = email.trim();
    expired = false;
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required String fullName,
    String? phone,
  }) async {
    lastRegisteredName = fullName;
    lastRegisteredEmail = email;
    lastRegisteredPhone = phone;
    if (signUpException != null) {
      throw signUpException!;
    }
    final outcome = signUpOutcome ??
        SignUpResult(status: SignUpStatus.signedIn, email: email.trim());
    if (!outcome.requiresEmailVerification) {
      initialUserId = profile?.id ?? 'user-new';
      initialEmail = email.trim();
      expired = false;
    }
    return outcome;
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    initialUserId = null;
    initialEmail = null;
    expired = false;
  }

  @override
  Future<List<AppUserRole>> fetchCurrentRoles() async => roles;

  @override
  Future<UserProfile?> fetchCurrentProfile() async {
    if (profileException != null) {
      throw profileException!;
    }
    return profile;
  }

  @override
  Future<UserProfile> updateCurrentProfile({
    required String fullName,
    String? phone,
  }) async {
    lastUpdatedName = fullName;
    lastUpdatedPhone = phone;
    profile = (profile ??
            UserProfile(id: initialUserId ?? 'user-1', fullName: fullName))
        .copyWith(fullName: fullName, phone: phone);
    return profile!;
  }

  @override
  Future<List<AuthorityMembership>> fetchAuthorityMemberships() async =>
      authorities;

  @override
  Future<List<TeamMembership>> fetchTeamMemberships() async => teams;
}

class _StubLocationService implements LocationService {
  @override
  Future<LocationFetchResult> fetchCurrentLocation() async =>
      const LocationFetchResult.success(
        GpsCoordinates(latitude: 12.9716, longitude: 77.5946),
      );

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

void main() {
  test('AuthValidators validate citizen registration fields and prevent invalid input',
      () {
    expect(AuthValidators.validateFullName(''), isNotNull);
    expect(AuthValidators.validateFullName('A'), isNotNull);
    expect(AuthValidators.validateFullName('Priya Nair'), isNull);

    expect(AuthValidators.validateEmail('bad-email'), isNotNull);
    expect(AuthValidators.validateEmail('priya@example.com'), isNull);

    expect(AuthValidators.validateRegistrationPassword('short1A'), isNotNull);
    expect(
      AuthValidators.validateRegistrationPassword('lowercaseonly1'),
      isNotNull,
    );
    expect(
      AuthValidators.validateRegistrationPassword('NoDigitsHere'),
      isNotNull,
    );
    expect(
      AuthValidators.validateRegistrationPassword('StrongPass1'),
      isNull,
    );

    expect(
      AuthValidators.validateConfirmPassword('Mismatch1', 'StrongPass1'),
      isNotNull,
    );
    expect(
      AuthValidators.validateConfirmPassword('StrongPass1', 'StrongPass1'),
      isNull,
    );

    expect(AuthValidators.validateOptionalPhone(''), isNull);
    expect(AuthValidators.validateOptionalPhone('123'), isNotNull);
    expect(AuthValidators.validateOptionalPhone('+91 98765 43210'), isNull);

    // Unknown/elevated client strings never map via tryFromApiKey.
    expect(AppUserRole.tryFromApiKey('super_fake'), isNull);
  });

  testWidgets(
      'Citizen registration validates fields, blocks privileged role picker, and handles verification/network errors',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authService = _FakeAuthService(
      signUpOutcome: const SignUpResult(
        status: SignUpStatus.emailVerificationRequired,
        email: 'priya@example.com',
      ),
    );

    await tester.pumpWidget(
      EcoCycleApp(
        authService: authService,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AuthScreen), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);

    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();

    // No privileged role selector is present on public registration.
    expect(find.text('Municipal Authority'), findsNothing);
    expect(find.text('Founder / Super Admin'), findsNothing);
    expect(
      find.textContaining('Public registration creates a Citizen account.'),
      findsOneWidget,
    );

    // Empty submit triggers validation errors.
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('register_submit_button')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('register_submit_button')),
    );
    await tester.pump();
    expect(find.text('Full name is required.'), findsOneWidget);
    expect(find.text('Email address is required.'), findsOneWidget);

    // Toggle password visibility icon works.
    final showButtons = find.byTooltip('Show password');
    expect(showButtons, findsWidgets);
    await tester.tap(showButtons.first);
    await tester.pump();
    expect(find.byTooltip('Hide password'), findsOneWidget);

    // Fill valid citizen fields -> email verification notice shown.
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_name_field')),
      'Priya Nair',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_email_field')),
      'priya@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_phone_field')),
      '+91 98765 43210',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_password_field')),
      'GreenCity9',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_confirm_field')),
      'GreenCity9',
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('register_submit_button')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('register_submit_button')),
    );
    await tester.pumpAndSettle();

    expect(authService.lastRegisteredName, 'Priya Nair');
    expect(authService.lastRegisteredPhone, '+91 98765 43210');
    expect(
      find.textContaining('Verify priya@example.com using the link sent'),
      findsOneWidget,
    );

    // Duplicate registration surfaces clean error on Register tab.
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    authService.signUpException = const AuthServiceException(
      kind: AuthFailureKind.emailAlreadyRegistered,
      message:
          'An account with this email already exists. Please sign in instead.',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_password_field')),
      'GreenCity9',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('register_confirm_field')),
      'GreenCity9',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('register_submit_button')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('register_submit_button')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'An account with this email already exists. Please sign in instead.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    // Network failure on login surfaces clean error without logging in.
    authService.signInException = const AuthServiceException(
      kind: AuthFailureKind.networkError,
      message: 'Internet unavailable. Connect to the network to sign in.',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('login_password_field')),
      'GreenCity9',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('login_submit_button')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Internet unavailable. Connect to the network to sign in.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Login, Citizen Home routing, Profile update, and Logout work securely',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authService = _FakeAuthService(
      profile: const UserProfile(
        id: 'cit-1',
        fullName: 'Priya Nair',
        email: 'priya@example.com',
        phone: '9876543210',
        isActive: true,
      ),
      roles: const [AppUserRole.citizen],
      signInException: const AuthServiceException(
        kind: AuthFailureKind.invalidCredentials,
        message: 'Incorrect email or password. Please check and try again.',
      ),
    );

    await tester.pumpWidget(
      EcoCycleApp(
        authService: authService,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();

    // Invalid credentials rejected.
    await tester.enterText(
      find.byKey(const ValueKey<String>('login_email_field')),
      'priya@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('login_password_field')),
      'WrongPass1',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('login_submit_button')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Incorrect email or password. Please check and try again.'),
      findsOneWidget,
    );

    // Valid credentials sign in -> loads profile -> opens Citizen Home Dashboard.
    authService.signInException = null;
    await tester.tap(
      find.byKey(const ValueKey<String>('login_submit_button')),
    );
    await tester.pump();
    expect(find.text('Welcome back, Priya Nair'), findsOneWidget);

    // Profile tab shows verified Citizen role & allows Sign Out.
    await tester.tap(find.text('Profile'));
    await tester.pump();
    expect(find.text('Profile & Account'), findsOneWidget);
    expect(find.text('Citizen'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('profile_sign_out_button')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('profile_sign_out_button')),
    );
    await tester.pumpAndSettle();

    expect(authService.signOutCalled, isTrue);
    expect(find.byType(AuthScreen), findsOneWidget);
  });

  testWidgets(
      'Session restoration, expired sessions, and profile unavailable states behave reliably',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // 1. Existing valid session restores directly to Citizen Home.
    final persistedAuth = _FakeAuthService(
      initialUserId: 'cit-2',
      initialEmail: 'arjun@example.com',
      profile: const UserProfile(
        id: 'cit-2',
        fullName: 'Arjun Rao',
        email: 'arjun@example.com',
        isActive: true,
      ),
      roles: const [AppUserRole.citizen],
    );

    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('persisted-app'),
        authService: persistedAuth,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pump();
    expect(find.text('Welcome back, Arjun Rao'), findsOneWidget);

    // Emitting expired token transitions back to AuthScreen with expiry banner.
    persistedAuth.emitEvent(
      const AuthSessionEvent(
        kind: AuthChangeKind.tokenRefreshed,
        userId: 'cit-2',
        isExpired: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(
      find.text('Your session has expired. Please sign in again.'),
      findsOneWidget,
    );

    // 2. Startup expired session signs out cleanly to AuthScreen.
    final expiredStartupAuth = _FakeAuthService(
      initialUserId: 'cit-3',
      expired: true,
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('expired-app'),
        authService: expiredStartupAuth,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(expiredStartupAuth.signOutCalled, isTrue);
    expect(find.byType(AuthScreen), findsOneWidget);
    expect(
      find.text('Your previous session expired. Please sign in again.'),
      findsOneWidget,
    );

    // 3. Profile unavailable / network error blocks access with Retry and recovers.
    final missingProfileAuth = _FakeAuthService(
      initialUserId: 'cit-4',
      profileException: const AuthServiceException(
        kind: AuthFailureKind.networkError,
        message: 'Internet unavailable while loading your profile.',
      ),
      roles: const [AppUserRole.citizen],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('missing-profile-app'),
        authService: missingProfileAuth,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Profile Unavailable'), findsOneWidget);
    expect(
      find.text('Internet unavailable while loading your profile.'),
      findsOneWidget,
    );

    missingProfileAuth.profileException = null;
    missingProfileAuth.profile = const UserProfile(
      id: 'cit-4',
      fullName: 'Recovered Citizen',
      isActive: true,
    );
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Welcome back, Recovered Citizen'), findsOneWidget);
  });

  testWidgets(
      'RBAC routes authorized privileged roles cleanly and denies unauthorized/inactive accounts',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // 1. Municipal Authority without active authority_staff link -> Access Denied.
    final unlinkedAuthority = _FakeAuthService(
      initialUserId: 'auth-unlinked',
      profile: const UserProfile(
        id: 'auth-unlinked',
        fullName: 'Unlinked Officer',
        isActive: true,
      ),
      roles: const [AppUserRole.municipalAuthority],
      authorities: const [],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('unlinked-auth'),
        authService: unlinkedAuthority,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Access Denied'), findsOneWidget);
    expect(
      find.text(
        'Your Municipal Authority role is not linked to an active registered authority.',
      ),
      findsOneWidget,
    );

    // 2. Inactive profile -> Access Denied.
    final inactiveUser = _FakeAuthService(
      initialUserId: 'inactive-1',
      profile: const UserProfile(
        id: 'inactive-1',
        fullName: 'Suspended User',
        isActive: false,
      ),
      roles: const [AppUserRole.citizen],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('inactive-user'),
        authService: inactiveUser,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Access Denied'), findsOneWidget);

    // 3. Authorized Municipal Authority -> PrivilegedWorkspaceScreen.
    final validAuthority = _FakeAuthService(
      initialUserId: 'auth-1',
      profile: const UserProfile(
        id: 'auth-1',
        fullName: 'Ward Inspector',
        isActive: true,
      ),
      roles: const [AppUserRole.municipalAuthority],
      authorities: const [
        AuthorityMembership(
          authorityId: 'ward-4-auth',
          authorityName: 'Greenwood Sanitation Board',
          isActive: true,
        ),
      ],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('valid-auth'),
        authService: validAuthority,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PrivilegedWorkspaceScreen), findsOneWidget);
    expect(find.text('Municipal Authority'), findsOneWidget);
    expect(find.text('• Greenwood Sanitation Board'), findsOneWidget);

    // 4. Authorized Collection Team -> PrivilegedWorkspaceScreen.
    final validTeam = _FakeAuthService(
      initialUserId: 'team-1',
      profile: const UserProfile(
        id: 'team-1',
        fullName: 'Route Crew Lead',
        isActive: true,
      ),
      roles: const [AppUserRole.collectionTeam],
      teams: const [
        TeamMembership(
          teamId: 'crew-alpha',
          teamName: 'Zone A Rapid Response',
          isLead: true,
          isActive: true,
        ),
      ],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('valid-team'),
        authService: validTeam,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PrivilegedWorkspaceScreen), findsOneWidget);
    expect(find.text('Collection Team'), findsOneWidget);
    expect(find.text('• Zone A Rapid Response (Lead)'), findsOneWidget);

    // 5. Authorized Founder / Super Admin -> PrivilegedWorkspaceScreen.
    final validAdmin = _FakeAuthService(
      initialUserId: 'founder-1',
      profile: const UserProfile(
        id: 'founder-1',
        fullName: 'EcoCycle Founder',
        isActive: true,
      ),
      roles: const [AppUserRole.admin],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('valid-admin'),
        authService: validAdmin,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PrivilegedWorkspaceScreen), findsOneWidget);
    expect(find.text('Founder / Super Admin'), findsOneWidget);

    // 6. Inactive municipal authority record -> Access Denied.
    final inactiveAuthority = _FakeAuthService(
      initialUserId: 'auth-inactive-org',
      profile: const UserProfile(
        id: 'auth-inactive-org',
        fullName: 'Deactivated Board Staff',
        isActive: true,
      ),
      roles: const [AppUserRole.municipalAuthority],
      authorities: const [
        AuthorityMembership(
          authorityId: 'inactive-org',
          authorityName: 'Closed Ward Board',
          isActive: false,
        ),
      ],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('inactive-auth-org'),
        authService: inactiveAuthority,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Access Denied'), findsOneWidget);

    // 7. Unlinked collection team -> Access Denied.
    final unlinkedTeam = _FakeAuthService(
      initialUserId: 'team-unlinked',
      profile: const UserProfile(
        id: 'team-unlinked',
        fullName: 'Unlinked Crew',
        isActive: true,
      ),
      roles: const [AppUserRole.collectionTeam],
      teams: const [],
    );
    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('unlinked-team'),
        authService: unlinkedTeam,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Access Denied'), findsOneWidget);
    expect(
      find.text(
        'Your Collection Team role is not assigned to an active collection team.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'AuthGate evicts pushed protected routes on session expiry and isolates cross-user state',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authService = _FakeAuthService(
      initialUserId: 'user-a',
      initialEmail: 'a@example.com',
      profile: const UserProfile(
        id: 'user-a',
        fullName: 'Alice Green',
        email: 'a@example.com',
        isActive: true,
      ),
      roles: const [AppUserRole.citizen],
    );

    await tester.pumpWidget(
      EcoCycleApp(
        key: const ValueKey<String>('route-eviction-app'),
        authService: authService,
        reportService: SampleWasteReportService(seedReports: const []),
        locationService: _StubLocationService(),
      ),
    );
    await tester.pump();
    expect(find.text('Welcome back, Alice Green'), findsOneWidget);

    // Push protected ReportWasteScreen onto Navigator stack.
    await tester.ensureVisible(find.text('Report Waste'));
    await tester.tap(find.text('Report Waste'));
    await tester.pumpAndSettle();
    expect(find.text('Photo Evidence'), findsOneWidget);

    // Session expires while on ReportWasteScreen -> route must be evicted cleanly.
    authService.emitEvent(
      const AuthSessionEvent(
        kind: AuthChangeKind.tokenRefreshed,
        userId: 'user-a',
        isExpired: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Photo Evidence'), findsNothing);
    expect(find.byType(AuthScreen), findsOneWidget);

    // Sign in as User B -> isolated dashboard renders User B, never User A.
    authService.profile = const UserProfile(
      id: 'user-b',
      fullName: 'Bala Kumar',
      email: 'b@example.com',
      isActive: true,
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('login_email_field')),
      'b@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('login_password_field')),
      'StrongPass1',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('login_submit_button')),
    );
    await tester.pump();
    expect(find.text('Welcome back, Bala Kumar'), findsOneWidget);
    expect(find.text('Welcome back, Alice Green'), findsNothing);
  });

  test('AuthController.updateProfile preserves backend roles and updates editable fields only',
      () async {
    final authService = _FakeAuthService(
      initialUserId: 'cit-5',
      profile: const UserProfile(
        id: 'cit-5',
        fullName: 'Old Name',
        isActive: true,
      ),
      roles: const [AppUserRole.citizen],
    );
    final controller = AuthController(authService: authService);
    await controller.initialize();

    await controller.updateProfile(
      fullName: 'Updated Name',
      phone: '9999988888',
    );

    expect(authService.lastUpdatedName, 'Updated Name');
    expect(authService.lastUpdatedPhone, '9999988888');
    expect(controller.session?.profile.fullName, 'Updated Name');
    expect(controller.session?.roles, [AppUserRole.citizen]);
    controller.dispose();
  });
}
