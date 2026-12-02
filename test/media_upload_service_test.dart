import 'dart:convert';
import 'dart:io';

import 'package:chirkut/core/config/cloudinary_config.dart';
import 'package:chirkut/core/services/media_upload_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late File tempFile;

  setUp(() {
    tempFile = File(
      '${Directory.systemTemp.path}/chirkut_upload_test.bin',
    )..writeAsBytesSync(const [1, 2, 3, 4]);
  });

  tearDown(() {
    if (tempFile.existsSync()) tempFile.deleteSync();
  });

  test('config points at the Chirkut Cloudinary account', () {
    expect(CloudinaryConfig.cloudName, 'kl4ojpt1');
    expect(CloudinaryConfig.uploadPreset, 'chirkut_unsigned');
    expect(
      CloudinaryConfig.uploadUrl,
      'https://api.cloudinary.com/v1_1/kl4ojpt1/auto/upload',
    );
  });

  test('upload posts to Cloudinary and returns secure_url', () async {
    String? requestedUrl;
    final client = MockClient((request) async {
      requestedUrl = request.url.toString();
      return http.Response(
        jsonEncode({
          'secure_url':
              'https://res.cloudinary.com/kl4ojpt1/image/upload/v1/chat_media/abc/pic.jpg',
        }),
        200,
      );
    });

    final url = await MediaUploadService(client).upload(
      tempFile,
      folder: 'chat_media/abc',
    );

    expect(requestedUrl, CloudinaryConfig.uploadUrl);
    expect(url, startsWith('https://res.cloudinary.com/kl4ojpt1/'));
  });

  test('upload throws MediaUploadException on a non-2xx response', () async {
    final client = MockClient(
      (_) async => http.Response('{"error":{"message":"bad preset"}}', 400),
    );

    await expectLater(
      MediaUploadService(client).upload(tempFile),
      throwsA(isA<MediaUploadException>()),
    );
  });

  test('upload throws MediaUploadException when secure_url is missing',
      () async {
    final client = MockClient((_) async => http.Response('{}', 200));

    await expectLater(
      MediaUploadService(client).upload(tempFile),
      throwsA(isA<MediaUploadException>()),
    );
  });
}
