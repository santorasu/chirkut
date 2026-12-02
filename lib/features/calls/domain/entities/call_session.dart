import 'package:cloud_firestore/cloud_firestore.dart';

enum CallKind { audio, video }

enum CallStatus { ringing, ongoing, ended, declined }

/// A 1-1 call, stored in `calls/{id}`.
///
/// The caller creates the document with the WebRTC offer; the callee
/// answers by writing the answer and flipping [status] to ongoing.
/// ICE candidates live in subcollections `callerCandidates` and
/// `calleeCandidates` under the call document.
class CallSession {
  final String id;
  final String callerId;
  final String callerName;
  final String calleeId;
  final String calleeName;
  final String conversationId;
  final CallKind kind;
  final CallStatus status;
  final Map<String, dynamic>? offer;
  final Map<String, dynamic>? answer;
  final DateTime createdAt;

  const CallSession({
    required this.id,
    required this.callerId,
    required this.callerName,
    required this.calleeId,
    required this.calleeName,
    required this.conversationId,
    required this.kind,
    required this.status,
    this.offer,
    this.answer,
    required this.createdAt,
  });

  bool get isVideo => kind == CallKind.video;

  factory CallSession.fromMap(String id, Map<String, dynamic> map) {
    return CallSession(
      id: id,
      callerId: (map['callerId'] as String?) ?? '',
      callerName: (map['callerName'] as String?) ?? '',
      calleeId: (map['calleeId'] as String?) ?? '',
      calleeName: (map['calleeName'] as String?) ?? '',
      conversationId: (map['conversationId'] as String?) ?? '',
      kind: (map['kind'] as String?) == 'video' ? CallKind.video : CallKind.audio,
      status: switch (map['status'] as String?) {
        'ongoing' => CallStatus.ongoing,
        'ended' => CallStatus.ended,
        'declined' => CallStatus.declined,
        _ => CallStatus.ringing,
      },
      offer: (map['offer'] as Map<dynamic, dynamic>?)
          ?.map((k, v) => MapEntry(k as String, v)),
      answer: (map['answer'] as Map<dynamic, dynamic>?)
          ?.map((k, v) => MapEntry(k as String, v)),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'callerId': callerId,
        'callerName': callerName,
        'calleeId': calleeId,
        'calleeName': calleeName,
        'conversationId': conversationId,
        'kind': kind.name,
        'status': status.name,
        'offer': offer,
        'answer': answer,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  CallSession copyWith({
    CallStatus? status,
    Map<String, dynamic>? offer,
    Map<String, dynamic>? answer,
  }) {
    return CallSession(
      id: id,
      callerId: callerId,
      callerName: callerName,
      calleeId: calleeId,
      calleeName: calleeName,
      conversationId: conversationId,
      kind: kind,
      status: status ?? this.status,
      offer: offer ?? this.offer,
      answer: answer ?? this.answer,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CallSession &&
      other.id == id &&
      other.callerId == callerId &&
      other.calleeId == calleeId &&
      other.kind == kind &&
      other.status == status &&
      other.createdAt == createdAt;

  @override
  int get hashCode =>
      Object.hash(id, callerId, calleeId, kind, status, createdAt);
}
