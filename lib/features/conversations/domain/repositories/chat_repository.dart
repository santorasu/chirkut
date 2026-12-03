import 'dart:io';

import '../entities/conversation.dart';
import '../entities/message.dart';

/// Reply context for an outgoing message: a snapshot of the quoted
/// message, stored on the new message so the quote survives the
/// original being deleted. All three are null for a normal message.
typedef ReplyInfo = ({
  String replyToId,
  String replyToSenderName,
  String replyToPreview,
});

abstract class ChatRepository {
  /// All conversations [uid] belongs to, most recent activity first.
  Stream<List<Conversation>> watchConversations(String uid);

  /// One conversation, live.
  Stream<Conversation?> watchConversation(String conversationId);

  /// Messages of a conversation, newest first.
  Stream<List<Message>> watchMessages(String conversationId);

  /// Open (creating if needed) the 1-1 conversation with [otherUid] and
  /// return its deterministic id.
  Future<String> openDirectConversation({
    required String myUid,
    required String otherUid,
  });

  /// Create a group conversation and return its id.
  Future<String> createGroup({
    required String creatorUid,
    required String name,
    required List<String> memberIds,
  });

  Future<void> sendText({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required String text,
    ReplyInfo? reply,
  });

  /// Upload [file] to Cloudinary, then post it as an image message.
  Future<void> sendImage({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required File file,
    ReplyInfo? reply,
  });

  /// Upload [file] to Cloudinary, then post it as a voice message.
  Future<void> sendVoice({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required File file,
    required int durationMs,
    ReplyInfo? reply,
  });

  /// Post a GIF message; [gifUrl] is already hosted (e.g. by Tenor).
  Future<void> sendGif({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required String gifUrl,
    ReplyInfo? reply,
  });

  /// Toggle [uid]'s reaction on a message: leaving the same [emoji]
  /// again removes it, a different one replaces it.
  Future<void> toggleReaction(
    String conversationId,
    String messageId,
    String uid,
    String emoji,
  );

  /// Reset [uid]'s unread count and mark incoming messages read
  /// (and add [uid] to their `readBy`).
  Future<void> markConversationRead(String conversationId, String uid);

  /// Mark incoming still-"sent" messages as delivered (the recipient's
  /// app is running and has received them).
  Future<void> markConversationDelivered(String conversationId, String uid);

  /// Soft-delete one of the sender's own messages.
  Future<void> deleteMessage(String conversationId, Message message);
}
