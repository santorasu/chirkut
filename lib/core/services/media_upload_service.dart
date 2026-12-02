import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/cloudinary_config.dart';

/// Thrown when a Cloudinary upload fails (network error, non-2xx
/// response, or a response without a usable URL). Callers surface this
/// the same way they surfaced Firebase Storage errors before: the
/// message is not sent and the user sees a failure notice.
class MediaUploadException implements Exception {
  final String message;

  MediaUploadException(this.message);

  @override
  String toString() => 'MediaUploadException: $message';
}

/// Uploads media files to Cloudinary using the unsigned upload preset
/// from [CloudinaryConfig] and returns the hosted `secure_url`.
///
/// Used for chat photos, voice clips — anything that used to go to
/// Firebase Storage. Display/playback code just loads the returned URL,
/// so nothing else in the app knows where the file lives.
class MediaUploadService {
  final http.Client _client;

  MediaUploadService([http.Client? client]) : _client = client ?? http.Client();

  /// Upload [file] and return its public `secure_url`.
  ///
  /// [folder] groups uploads inside the Cloudinary account (chat media
  /// uses `chat_media/<conversationId>`). `resource_type: auto` is baked
  /// into the endpoint, so images and .m4a voice clips both work.
  Future<String> upload(File file, {String? folder}) async {
    final request =
        http.MultipartRequest('POST', Uri.parse(CloudinaryConfig.uploadUrl))
          ..fields['upload_preset'] = CloudinaryConfig.uploadPreset;
    if (folder != null) {
      request.fields['folder'] = folder;
    }
    request.files.add(await http.MultipartFile.fromPath('file', file.path));

    final http.Response response;
    try {
      final streamed = await _client.send(request);
      response = await http.Response.fromStream(streamed);
    } catch (e) {
      throw MediaUploadException('Upload request failed: $e');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MediaUploadException(
        'Cloudinary upload failed (${response.statusCode}): ${response.body}',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw MediaUploadException(
        'Cloudinary returned an unreadable response: ${response.body}',
      );
    }
    final url = decoded is Map<String, dynamic>
        ? decoded['secure_url'] as String?
        : null;
    if (url == null || url.isEmpty) {
      throw MediaUploadException(
        'Cloudinary response had no secure_url: ${response.body}',
      );
    }
    return url;
  }
}
