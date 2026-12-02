/// Firebase setup gate.
///
/// While this is `false`, the app does NOT try to initialize Firebase and
/// instead opens a setup notice screen explaining the steps in README.md.
///
/// Connected 2026-12-01 to Chirkut's own Firebase project
/// (chirkut-51b46) — do not point this at the Meal Manager project.
class FirebaseConfig {
  FirebaseConfig._();

  static const bool isConfigured = true;
}
