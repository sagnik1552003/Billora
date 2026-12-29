import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/supabase_table.dart';
import '../../../core/errors/app_exception.dart';
import '../domain/shopkeeper.dart';

abstract interface class AuthRepository {
  /// Restored from the phone at startup, so a signed-in shopkeeper doesn't
  /// have to sign in again.
  Shopkeeper? get currentUser;

  /// Emits after every sign-in and sign-out (null = signed out).
  Stream<Shopkeeper?> get userChanges;

  Future<void> signIn({required String email, required String password});

  /// Returns false when the account must be confirmed by email before the
  /// first sign-in (a setting of the Supabase project).
  Future<bool> signUp({required String email, required String password});

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth);

  final GoTrueClient _auth;

  @override
  Shopkeeper? get currentUser => _toShopkeeper(_auth.currentUser);

  @override
  Stream<Shopkeeper?> get userChanges =>
      _auth.onAuthStateChange.map((state) => _toShopkeeper(state.session?.user));

  @override
  Future<void> signIn({required String email, required String password}) =>
      _guard(() => _auth.signInWithPassword(email: email, password: password));

  @override
  Future<bool> signUp({required String email, required String password}) async {
    final response =
        await _guard(() => _auth.signUp(email: email, password: password));
    return response.session != null;
  }

  @override
  Future<void> signOut() async {
    try {
      await _guard(_auth.signOut);
    } catch (_) {
      // Offline, the session is still removed from this phone, which is
      // what signing out means to the shopkeeper.
      if (_auth.currentSession != null) rethrow;
    }
  }

  static Shopkeeper? _toShopkeeper(User? user) =>
      user == null ? null : Shopkeeper(id: user.id, email: user.email ?? '');

  static Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run().timeout(const Duration(seconds: 20));
    } catch (e) {
      throw mapAuthError(e);
    }
  }
}

/// Translates Supabase Auth errors into an [AppException].
AppException mapAuthError(Object error) {
  if (error is! AuthException) return mapCloudError(error);
  final status = int.tryParse(error.statusCode ?? '');
  // Supabase reports "no answer from the server" as an error with no status.
  if (status == null || status >= 500) return NetworkException(cause: error);

  final reason = error.message.toLowerCase();
  final String message;
  if (status == 429) {
    message = 'Too many attempts. Wait a while and try again.';
  } else if (reason.contains('invalid login credentials')) {
    message = 'Wrong email or password.';
  } else if (reason.contains('not confirmed')) {
    message = 'Confirm your email first: open the link we sent, then sign in.';
  } else if (reason.contains('already registered')) {
    message = 'This email already has an account. Sign in instead.';
  } else {
    message = error.message;
  }
  return ServerException(message, cause: error, statusCode: status);
}

/// Null when Billora runs without Supabase: no accounts, data on the phone.
/// Both providers are filled in by `SessionScope`.
final authRepositoryProvider = Provider<AuthRepository?>((ref) => null);

final currentUserProvider = Provider<Shopkeeper?>((ref) => null);
