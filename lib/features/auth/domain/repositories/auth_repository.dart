import '../entities/app_user.dart';

abstract class AuthRepository {
  Stream<AppUser?> authStateChanges();

  /// Create an account with email + password and a display name.
  /// Also writes the public profile document in `users/{uid}`.
  /// Throws [AuthException] with a user-readable message on failure.
  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  });

  /// Sign in with email + password.
  /// Throws [AuthException] with a user-readable message on failure.
  Future<AppUser> signIn({required String email, required String password});

  Future<void> signOut();
}

/// User-readable auth failure.
class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => message;
}
