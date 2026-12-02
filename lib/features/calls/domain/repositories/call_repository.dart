import '../entities/call_room.dart';
import '../entities/call_session.dart';

abstract class CallRepository {
  /// The (single) currently-ringing 1-1 call addressed to [uid], if any.
  Stream<CallSession?> watchIncomingCall(String uid);

  /// Live state of one 1-1 call.
  Stream<CallSession?> watchCall(String callId);

  /// Live state of a group call room (null when no room doc exists).
  Stream<CallRoom?> watchRoom(String conversationId);

  /// Decline a ringing call without answering it.
  Future<void> declineCall(String callId);

  /// Mark a call ended (either side hangs up).
  Future<void> endCall(String callId);
}
