import '../entities/user_profile.dart';

abstract class UserRepository {
  /// Live profile for one user (null if the doc does not exist).
  Stream<UserProfile?> watchUser(String uid);

  /// One-shot profile read.
  Future<UserProfile?> getUser(String uid);

  /// All registered users except [excludeUid], ordered by name.
  Stream<List<UserProfile>> watchAllUsers({required String excludeUid});

  /// Prefix search over name and email. An empty query returns everyone
  /// (except [excludeUid]).
  Future<List<UserProfile>> searchUsers(String query,
      {required String excludeUid});

  /// Best-effort presence update: online now, or offline with a
  /// [lastSeen] timestamp.
  Future<void> setPresence(String uid, {required bool online});
}
