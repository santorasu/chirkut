import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/repositories/firestore_call_repository.dart';
import '../../domain/entities/call_room.dart';
import '../../domain/entities/call_session.dart';
import '../../domain/repositories/call_repository.dart';

final callRepositoryProvider = Provider<CallRepository>((ref) {
  return FirestoreCallRepository(ref.watch(firestoreProvider));
});

/// The currently ringing 1-1 call for the signed-in user, if any.
/// Drives the incoming-call listener.
final incomingCallProvider = StreamProvider<CallSession?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(callRepositoryProvider).watchIncomingCall(uid);
});

/// Live state of a group call room.
final callRoomProvider =
    StreamProvider.family<CallRoom?, String>((ref, conversationId) {
  return ref.watch(callRepositoryProvider).watchRoom(conversationId);
});
