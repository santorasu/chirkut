import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/gif_config.dart';

/// One GIF search result from Tenor: a lightweight [previewUrl] for the
/// picker grid and the full [url] stored on the sent message.
class GifResult {
  final String previewUrl;
  final String url;

  const GifResult({required this.previewUrl, required this.url});
}

/// Thin Tenor API v2 client (search + featured). Only used when
/// [GifConfig.tenorApiKey] is set.
class TenorService {
  final http.Client _client;

  TenorService([http.Client? client]) : _client = client ?? http.Client();

  static bool get isConfigured => GifConfig.tenorApiKey.isNotEmpty;

  Future<List<GifResult>> featured() => _fetch('featured', null);

  Future<List<GifResult>> search(String query) => _fetch('search', query);

  Future<List<GifResult>> _fetch(String endpoint, String? query) async {
    final uri = Uri.https(
      'tenor.googleapis.com',
      '/v2/$endpoint',
      <String, String>{
        'key': GifConfig.tenorApiKey,
        'client_key': 'chirkut_app',
        'limit': '24',
        'media_filter': 'gif,tinygif',
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      },
    );
    final response = await _client.get(uri);
    if (response.statusCode != 200) {
      throw StateError('Tenor request failed (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final results = decoded['results'] as List<dynamic>? ?? const [];
    return results.map((raw) {
      final formats =
          (raw as Map<String, dynamic>)['media_formats']
              as Map<String, dynamic>;
      final gif = formats['gif'] as Map<String, dynamic>?;
      final tiny = formats['tinygif'] as Map<String, dynamic>?;
      final full = (gif?['url'] ?? tiny?['url']) as String;
      return GifResult(previewUrl: (tiny?['url'] ?? full) as String, url: full);
    }).toList();
  }
}
