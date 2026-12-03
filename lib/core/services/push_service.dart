import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:googleapis_auth/auth_io.dart';

import '../../../firebase_options.dart';

/// Background FCM handler. Must be a top-level function; registered in
/// `main()`. Notification messages are displayed automatically by FCM —
/// this only guarantees Firebase is ready in the background isolate.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

/// Push notifications (FCM).
///
/// Receiving: on login the app registers this device with FCM and
/// stores its registration id on the user's profile doc
/// (`users/{uid}.fcmTokens`), foreground messages are shown as local
/// notifications, and background/terminated delivery is handled by
/// FCM itself.
///
/// Sending: after a chat message is saved, the *sender's app* posts to
/// the other members' tokens through the FCM HTTP v1 API. That API needs
/// a service-account key, which must never be committed to the (public)
/// repo: sending only activates when `assets/fcm_service_account.json`
/// exists in the app bundle (see README → "Push notifications"). Without
/// it, sending is skipped silently and everything else works as before.
///
/// Everything here is best-effort: push must never break chat.
class PushService {
  final FirebaseFirestore _firestore;

  PushService(this._firestore);

  /// Android channel used for message notifications (also declared as
  /// the FCM default channel in AndroidManifest.xml).
  static const String channelId = 'chirkut_messages';
  static const String _channelName = 'Messages';
  static const String _scope =
      'https://www.googleapis.com/auth/firebase.messaging';

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  String? _initializedUid;

  /// The latest registration id (FID) for this device, kept so logout
  /// can remove exactly it from the user's profile.
  String? _currentToken;
  StreamSubscription<String>? _registeredSubscription;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;

  AuthClient? _senderClient;
  String? _senderProjectId;
  bool _senderLoadAttempted = false;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  // -------------------------------------------------------------------
  // Receiving

  /// Request permission, register this device for FCM, save the
  /// registration id (FID) on [uid]'s profile, and start showing
  /// foreground messages as local notifications. The id is stored in
  /// the same `fcmTokens` array the sender side targets.
  /// Safe to call repeatedly; only the first call per uid does work.
  Future<void> initialize(String uid) async {
    if (_initializedUid == uid) return;
    _initializedUid = uid;
    try {
      await _initLocalNotifications();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      _registeredSubscription ??= messaging.onRegistered.listen((token) {
        _currentToken = token;
        final current = _initializedUid;
        if (current != null) unawaited(_saveToken(current, token));
      });
      await messaging.register();
      _foregroundSubscription ??= FirebaseMessaging.onMessage.listen(
        _showForegroundMessage,
      );
    } catch (_) {
      // Best effort — a later app start retries.
      _initializedUid = null;
    }
  }

  /// Remove this device's registration id from [uid]'s profile. Called
  /// on logout, before sign-out, so a signed-out phone stops receiving
  /// pushes.
  Future<void> removeCurrentToken(String uid) async {
    final token = _currentToken;
    if (token == null) return;
    try {
      await _users.doc(uid).update(<String, dynamic>{
        'fcmTokens': FieldValue.arrayRemove([token]),
      });
    } catch (_) {
      // Best effort only.
    }
  }

  Future<void> _saveToken(String uid, String token) async {
    try {
      await _users.doc(uid).update(<String, dynamic>{
        'fcmTokens': FieldValue.arrayUnion([token]),
      });
    } catch (_) {
      // Profile doc missing or offline — the next app start retries.
    }
  }

  Future<void> _initLocalNotifications() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localNotifications.initialize(settings: settings);
    final android = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        channelId,
        _channelName,
        description: 'New chat message notifications',
        importance: Importance.high,
      ),
    );
    await android?.requestNotificationsPermission();
  }

  Future<void> _showForegroundMessage(RemoteMessage message) async {
    try {
      final title =
          message.notification?.title ??
          message.data['title'] as String? ??
          'Chirkut';
      final body =
          message.notification?.body ?? message.data['body'] as String? ?? '';
      if (body.isEmpty) return;
      await _localNotifications.show(
        id:
            message.messageId?.hashCode ??
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            _channelName,
            channelDescription: 'New chat message notifications',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        payload: message.data['conversationId'] as String?,
      );
    } catch (_) {
      // Best effort only.
    }
  }

  // -------------------------------------------------------------------
  // Sending

  /// Notify every recipient of a new chat message. Silently does
  /// nothing when the service-account asset is not bundled.
  Future<void> sendMessageNotification({
    required List<String> recipientUids,
    required String title,
    required String body,
    required Map<String, String> data,
  }) async {
    try {
      final client = await _loadSenderClient();
      final projectId = _senderProjectId;
      if (client == null || projectId == null) return;
      final url = Uri.parse(
        'https://fcm.googleapis.com/v1/projects/$projectId/messages:send',
      );
      for (final uid in recipientUids) {
        final tokens = await _tokensFor(uid);
        for (final token in tokens) {
          try {
            await client.post(
              url,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(<String, dynamic>{
                'message': <String, dynamic>{
                  'token': token,
                  'notification': {'title': title, 'body': body},
                  'data': data,
                  'android': {
                    'notification': {'channel_id': channelId},
                  },
                },
              }),
            );
          } catch (_) {
            // One bad token must not stop the others.
          }
        }
      }
    } catch (_) {
      // Push is best-effort; the message itself is already saved.
    }
  }

  Future<List<String>> _tokensFor(String uid) async {
    final doc = await _users.doc(uid).get();
    final raw = doc.data()?['fcmTokens'] as List<dynamic>?;
    if (raw == null) return const [];
    return raw.map((e) => e as String).toList();
  }

  /// The FCM sender client, authenticated with the service account in
  /// `assets/fcm_service_account.json`. Returns null when the asset is
  /// absent (the normal case for repo builds) or unreadable.
  Future<AuthClient?> _loadSenderClient() async {
    if (_senderClient != null) return _senderClient;
    if (_senderLoadAttempted) return null;
    _senderLoadAttempted = true;
    try {
      final raw = await rootBundle.loadString(
        'assets/fcm_service_account.json',
      );
      final json = jsonDecode(raw) as Map<String, dynamic>;
      _senderProjectId = json['project_id'] as String?;
      if (_senderProjectId == null) return null;
      _senderClient = await clientViaServiceAccount(
        ServiceAccountCredentials.fromJson(json),
        [_scope],
      );
      return _senderClient;
    } catch (_) {
      return null;
    }
  }
}
