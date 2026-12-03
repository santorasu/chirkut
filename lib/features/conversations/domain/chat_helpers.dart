import 'entities/message.dart';

/// Pure helpers for chat bookkeeping (unit-tested).

/// Deterministic id for the 1-1 conversation between two users: the two
/// uids sorted and joined, so both phones compute the same id and always
/// open the same conversation document. Firebase uids never contain '_',
/// so the join is unambiguous.
String directConversationId(String uidA, String uidB) {
  final sorted = [uidA, uidB]..sort();
  return 'direct_${sorted[0]}_${sorted[1]}';
}

/// New unread-count map after [senderId] posts a message: everyone else
/// in the conversation gains one unread, the sender stays at 0.
Map<String, int> unreadAfterSend(
  Map<String, int> current,
  List<String> memberIds,
  String senderId,
) {
  final next = <String, int>{};
  for (final uid in memberIds) {
    next[uid] = uid == senderId ? 0 : (current[uid] ?? 0) + 1;
  }
  return next;
}

/// New unread-count map after [uid] opens the conversation.
Map<String, int> unreadAfterRead(Map<String, int> current, String uid) {
  if (!current.containsKey(uid)) return current;
  return <String, int>{...current, uid: 0};
}

/// Short preview of a message for the chat list and the conversation's
/// `lastMessage` field.
String messagePreview(Message message) {
  if (message.isDeleted) return 'This message was deleted';
  return switch (message.type) {
    MessageType.text =>
      message.text.length > 80
          ? '${message.text.substring(0, 80)}…'
          : message.text,
    MessageType.image => '📷 Photo',
    MessageType.voice => '🎤 Voice message',
    MessageType.gif => '🎞️ GIF',
  };
}

/// Preview stored on a reply (`Message.replyToPreview`): the quoted
/// message's text (trimmed) or a short label for media messages.
String replyPreview(Message message) {
  if (message.isDeleted) return 'This message was deleted';
  return switch (message.type) {
    MessageType.text =>
      message.text.length > 60
          ? '${message.text.substring(0, 60)}…'
          : message.text,
    MessageType.image => 'Photo',
    MessageType.voice => 'Voice message',
    MessageType.gif => 'GIF',
  };
}
