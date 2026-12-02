import 'package:cloud_firestore/cloud_firestore.dart';

enum ConversationType { direct, group }

/// A conversation, stored in `conversations/{id}`.
///
/// Direct (1-1) conversations use a deterministic id built from the two
/// member uids (see `chat_helpers.dart`), so both sides always land on the
/// same conversation. Group conversations get a random id and a [name].
///
/// [unreadCounts] maps uid → number of unread messages for that member;
/// it is bumped for everyone except the sender on each new message and
/// reset to 0 when a member opens the conversation.
class Conversation {
  final String id;
  final ConversationType type;
  final String? name;
  final List<String> memberIds;
  final String? lastMessage;
  final String? lastMessageType;
  final String? lastSenderId;
  final DateTime? lastMessageAt;
  final Map<String, int> unreadCounts;
  final String createdBy;
  final DateTime createdAt;

  const Conversation({
    required this.id,
    required this.type,
    this.name,
    required this.memberIds,
    this.lastMessage,
    this.lastMessageType,
    this.lastSenderId,
    this.lastMessageAt,
    this.unreadCounts = const {},
    required this.createdBy,
    required this.createdAt,
  });

  bool get isGroup => type == ConversationType.group;

  int unreadFor(String uid) => unreadCounts[uid] ?? 0;

  /// The other member of a direct conversation (null for groups).
  String? otherMemberId(String myUid) {
    if (isGroup) return null;
    for (final id in memberIds) {
      if (id != myUid) return id;
    }
    return null;
  }

  factory Conversation.fromMap(String id, Map<String, dynamic> map) {
    final rawCounts = map['unreadCounts'] as Map<dynamic, dynamic>?;
    return Conversation(
      id: id,
      type: (map['type'] as String?) == 'group'
          ? ConversationType.group
          : ConversationType.direct,
      name: map['name'] as String?,
      memberIds: ((map['memberIds'] as List<dynamic>?) ?? const [])
          .map((e) => e as String)
          .toList(),
      lastMessage: map['lastMessage'] as String?,
      lastMessageType: map['lastMessageType'] as String?,
      lastSenderId: map['lastSenderId'] as String?,
      lastMessageAt: (map['lastMessageAt'] as Timestamp?)?.toDate(),
      unreadCounts: rawCounts == null
          ? const {}
          : rawCounts.map(
              (key, value) =>
                  MapEntry(key as String, (value as num).toInt()),
            ),
      createdBy: (map['createdBy'] as String?) ?? '',
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'type': isGroup ? 'group' : 'direct',
        'name': name,
        'memberIds': memberIds,
        'lastMessage': lastMessage,
        'lastMessageType': lastMessageType,
        'lastSenderId': lastSenderId,
        'lastMessageAt':
            lastMessageAt == null ? null : Timestamp.fromDate(lastMessageAt!),
        'unreadCounts': unreadCounts,
        'createdBy': createdBy,
        'createdAt': Timestamp.fromDate(createdAt),
      };

  Conversation copyWith({
    String? name,
    List<String>? memberIds,
    String? lastMessage,
    String? lastMessageType,
    String? lastSenderId,
    DateTime? lastMessageAt,
    Map<String, int>? unreadCounts,
  }) {
    return Conversation(
      id: id,
      type: type,
      name: name ?? this.name,
      memberIds: memberIds ?? this.memberIds,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageType: lastMessageType ?? this.lastMessageType,
      lastSenderId: lastSenderId ?? this.lastSenderId,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      unreadCounts: unreadCounts ?? this.unreadCounts,
      createdBy: createdBy,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Conversation &&
      other.id == id &&
      other.type == type &&
      other.name == name &&
      other.lastMessage == lastMessage &&
      other.lastSenderId == lastSenderId &&
      other.lastMessageAt == lastMessageAt &&
      other.createdBy == createdBy &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, type, name, lastMessage, lastSenderId,
      lastMessageAt, createdBy, createdAt);
}
