import 'package:cloud_firestore/cloud_firestore.dart';

/// A group audio call room, stored in `callRooms/{conversationId}` —
/// at most one active room per group conversation.
///
/// Participants keep a WebRTC mesh: one peer connection per pair.
/// Signaling messages (offer/answer/candidate/bye) are documents in the
/// `signals` subcollection, each addressed `from` one uid `to` another.
class CallRoom {
  final String conversationId;
  final String hostId;
  final bool isActive;
  final List<String> participantIds;
  final DateTime createdAt;

  const CallRoom({
    required this.conversationId,
    required this.hostId,
    this.isActive = true,
    this.participantIds = const [],
    required this.createdAt,
  });

  factory CallRoom.fromMap(String conversationId, Map<String, dynamic> map) {
    return CallRoom(
      conversationId: conversationId,
      hostId: (map['hostId'] as String?) ?? '',
      isActive: (map['status'] as String?) != 'ended',
      participantIds: ((map['participants'] as List<dynamic>?) ?? const [])
          .map((e) => e as String)
          .toList(),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'conversationId': conversationId,
        'hostId': hostId,
        'status': isActive ? 'active' : 'ended',
        'participants': participantIds,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  @override
  bool operator ==(Object other) =>
      other is CallRoom &&
      other.conversationId == conversationId &&
      other.hostId == hostId &&
      other.isActive == isActive &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(conversationId, hostId, isActive, createdAt);
}
