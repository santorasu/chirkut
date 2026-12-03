import 'package:cloud_firestore/cloud_firestore.dart';

enum MessageType { text, image, voice, gif }

enum MessageStatus { sent, delivered, read }

/// One message, stored in `conversations/{conversationId}/messages/{id}`.
///
/// [status] drives the ticks on 1-1 chats: sent → delivered (the other
/// phone has the app open and received it) → read (they opened the chat).
/// For groups, [readBy] accumulates the uids that have opened the chat
/// since the message arrived; the UI shows no ticks there.
///
/// Replies store a snapshot of the quoted message ([replyToId],
/// [replyToSenderName], [replyToPreview]) so the quote still renders if
/// the original is later deleted. [reactions] maps uid → emoji for the
/// reaction each member left on this message.
///
/// Deleting is soft: [isDeleted] hides the content and the bubble shows
/// "This message was deleted".
class Message {
  final String id;
  final String senderId;
  final String senderName;
  final MessageType type;
  final String text;
  final String? mediaUrl;
  final int? durationMs;
  final MessageStatus status;
  final List<String> readBy;
  final bool isDeleted;
  final String? replyToId;
  final String? replyToSenderName;
  final String? replyToPreview;
  final Map<String, String> reactions;
  final DateTime createdAt;

  const Message({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.type,
    this.text = '',
    this.mediaUrl,
    this.durationMs,
    this.status = MessageStatus.sent,
    this.readBy = const [],
    this.isDeleted = false,
    this.replyToId,
    this.replyToSenderName,
    this.replyToPreview,
    this.reactions = const {},
    required this.createdAt,
  });

  bool get isReply => replyToId != null;

  factory Message.fromMap(String id, Map<String, dynamic> map) {
    final rawReactions = map['reactions'] as Map<dynamic, dynamic>?;
    return Message(
      id: id,
      senderId: (map['senderId'] as String?) ?? '',
      senderName: (map['senderName'] as String?) ?? '',
      type: switch (map['type'] as String?) {
        'image' => MessageType.image,
        'voice' => MessageType.voice,
        'gif' => MessageType.gif,
        _ => MessageType.text,
      },
      text: (map['text'] as String?) ?? '',
      mediaUrl: map['mediaUrl'] as String?,
      durationMs: (map['durationMs'] as num?)?.toInt(),
      status: switch (map['status'] as String?) {
        'delivered' => MessageStatus.delivered,
        'read' => MessageStatus.read,
        _ => MessageStatus.sent,
      },
      readBy: ((map['readBy'] as List<dynamic>?) ?? const [])
          .map((e) => e as String)
          .toList(),
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      replyToId: map['replyToId'] as String?,
      replyToSenderName: map['replyToSenderName'] as String?,
      replyToPreview: map['replyToPreview'] as String?,
      reactions: rawReactions == null
          ? const {}
          : rawReactions.map(
              (key, value) => MapEntry(key as String, value as String),
            ),
      createdAt: (map['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'senderId': senderId,
    'senderName': senderName,
    'type': type.name,
    'text': text,
    'mediaUrl': mediaUrl,
    'durationMs': durationMs,
    'status': status.name,
    'readBy': readBy,
    'isDeleted': isDeleted,
    'replyToId': replyToId,
    'replyToSenderName': replyToSenderName,
    'replyToPreview': replyToPreview,
    'reactions': reactions,
    'createdAt': Timestamp.fromDate(createdAt),
  };

  Message copyWith({
    String? text,
    String? mediaUrl,
    MessageStatus? status,
    List<String>? readBy,
    bool? isDeleted,
    String? replyToId,
    String? replyToSenderName,
    String? replyToPreview,
    Map<String, String>? reactions,
  }) {
    return Message(
      id: id,
      senderId: senderId,
      senderName: senderName,
      type: type,
      text: text ?? this.text,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      durationMs: durationMs,
      status: status ?? this.status,
      readBy: readBy ?? this.readBy,
      isDeleted: isDeleted ?? this.isDeleted,
      replyToId: replyToId ?? this.replyToId,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      replyToPreview: replyToPreview ?? this.replyToPreview,
      reactions: reactions ?? this.reactions,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Message &&
      other.id == id &&
      other.senderId == senderId &&
      other.senderName == senderName &&
      other.type == type &&
      other.text == text &&
      other.mediaUrl == mediaUrl &&
      other.durationMs == durationMs &&
      other.status == status &&
      other.isDeleted == isDeleted &&
      other.replyToId == replyToId &&
      other.replyToSenderName == replyToSenderName &&
      other.replyToPreview == replyToPreview &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    senderId,
    senderName,
    type,
    text,
    mediaUrl,
    durationMs,
    status,
    isDeleted,
    replyToId,
    replyToSenderName,
    replyToPreview,
    createdAt,
  );
}
