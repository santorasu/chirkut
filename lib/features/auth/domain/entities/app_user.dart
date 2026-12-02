/// The signed-in user, mapped from a Firebase Auth user.
/// The full profile (photo, presence, …) lives in `users/{uid}` — see
/// the users feature's `UserProfile`.
class AppUser {
  final String uid;
  final String email;
  final String displayName;

  const AppUser({
    required this.uid,
    required this.email,
    required this.displayName,
  });
}
