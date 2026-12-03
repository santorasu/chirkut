import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/media_upload_service.dart';
import '../services/push_service.dart';
import '../services/tenor_service.dart';

/// Whether Firebase initialized successfully at startup.
/// Overridden in `main()` with the real result. When false, the router sends
/// every route to the setup notice screen and no Firebase-backed provider
/// should be read.
final firebaseReadyProvider = Provider<bool>((ref) => false);

/// Raw Firebase singletons. Only read these when [firebaseReadyProvider]
/// is true.
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

/// Media uploads (chat photos, voice clips) go to Cloudinary, not
/// Firebase Storage — see [MediaUploadService].
final mediaUploadServiceProvider = Provider<MediaUploadService>(
  (ref) => MediaUploadService(),
);

/// Push notifications (FCM) — see [PushService]. Only read when
/// [firebaseReadyProvider] is true.
final pushServiceProvider = Provider<PushService>(
  (ref) => PushService(ref.watch(firestoreProvider)),
);

/// GIF search (Tenor) for the chat composer — see [TenorService].
final tenorServiceProvider = Provider<TenorService>((ref) => TenorService());
