/// Tenor settings for GIF search in the chat composer.
///
/// GIFs are searched through the free Tenor API v2. It needs an API key:
/// create a free Google Cloud project, enable the "Tenor API" and copy
/// the key from https://developers.google.com/tenor/guides/quickstart —
/// then paste it below. While the key is empty, the GIF picker shows a
/// short note instead of results (nothing crashes).
class GifConfig {
  GifConfig._();

  /// Free Tenor API key. Empty = GIF search disabled.
  static const String tenorApiKey = '';
}
