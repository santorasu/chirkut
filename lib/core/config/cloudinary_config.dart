/// Cloudinary settings for media uploads (chat photos and voice clips).
///
/// Firebase Storage is NOT used: new Firebase projects require the paid
/// Blaze plan just to create a Storage bucket, so media goes to
/// Cloudinary's free plan instead. Uploads are *unsigned* (the preset
/// below is an unsigned upload preset), so no API secret ships in the
/// app. The returned `secure_url` is what gets stored in Firestore as a
/// message's `mediaUrl` / a profile's `photoUrl`.
///
/// To point the app at another Cloudinary account: create a free account
/// at cloudinary.com, copy the cloud name from the dashboard, create an
/// unsigned upload preset (Settings → Upload → Upload presets), and
/// change these two values.
class CloudinaryConfig {
  CloudinaryConfig._();

  static const String cloudName = 'kl4ojpt1';

  static const String uploadPreset = 'chirkut_unsigned';

  /// Unsigned upload endpoint. `auto` lets one endpoint accept both
  /// images and audio (.m4a voice clips).
  static String get uploadUrl =>
      'https://api.cloudinary.com/v1_1/$cloudName/auto/upload';
}
