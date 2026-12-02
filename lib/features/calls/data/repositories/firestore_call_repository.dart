import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/call_room.dart';
import '../../domain/entities/call_session.dart';
import '../../domain/repositories/call_repository.dart';

class FirestoreCallRepository implements CallRepository {
  final FirebaseFirestore _firestore;

  FirestoreCallRepository(this._firestore);

  CollectionReference<Map<String, dynamic>> get _calls =>
      _firestore.collection('calls');

  CollectionReference<Map<String, dynamic>> get _rooms =>
      _firestore.collection('callRooms');

  @override
  Stream<CallSession?> watchIncomingCall(String uid) {
    return _calls
        .where('calleeId', isEqualTo: uid)
        .where('status', isEqualTo: CallStatus.ringing.name)
        .snapshots()
        .map((snapshot) {
      if (snapshot.docs.isEmpty) return null;
      final calls = snapshot.docs
          .map((doc) => CallSession.fromMap(doc.id, doc.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return calls.first;
    });
  }

  @override
  Stream<CallSession?> watchCall(String callId) {
    return _calls.doc(callId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : CallSession.fromMap(doc.id, data);
    });
  }

  @override
  Stream<CallRoom?> watchRoom(String conversationId) {
    return _rooms.doc(conversationId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : CallRoom.fromMap(doc.id, data);
    });
  }

  @override
  Future<void> declineCall(String callId) {
    return _calls.doc(callId).update(<String, dynamic>{
      'status': CallStatus.declined.name,
      'endedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> endCall(String callId) {
    return _calls.doc(callId).update(<String, dynamic>{
      'status': CallStatus.ended.name,
      'endedAt': FieldValue.serverTimestamp(),
    });
  }
}
