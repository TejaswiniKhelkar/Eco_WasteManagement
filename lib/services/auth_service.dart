import 'package:supabase_flutter/supabase_flutter.dart';

/// Application roles aligned with `public.app_role` in PostgreSQL.
enum AppUserRole {
  citizen('citizen'),
  municipalAuthority('municipal_authority'),
  collectionTeam('collection_team'),
  admin('admin');

  const AppUserRole(this.apiKey);

  final String apiKey;

  static AppUserRole fromApiKey(String? raw) {
    return AppUserRole.values.firstWhere(
      (role) => role.apiKey == raw,
      orElse: () => AppUserRole.citizen,
    );
  }
}

/// Authentication & role-lookup abstraction for EcoCycle.
abstract interface class AuthService {
  String? get currentUserId;
  bool get isSignedIn;

  Future<void> signInWithPassword({
    required String email,
    required String password,
  });

  Future<void> signUp({
    required String email,
    required String password,
    required String fullName,
  });

  Future<void> signOut();

  Future<List<AppUserRole>> fetchCurrentRoles();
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
  bool get isSignedIn => client.auth.currentUser != null;

  @override
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<void> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    await client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
  }

  @override
  Future<void> signOut() => client.auth.signOut();

  @override
  Future<List<AppUserRole>> fetchCurrentRoles() async {
    final userId = currentUserId;
    if (userId == null) return const [];

    final rows = await client
        .from('user_roles')
        .select('role')
        .eq('user_id', userId);

    return rows
        .map((row) => AppUserRole.fromApiKey(row['role'] as String?))
        .toList(growable: false);
  }
}
