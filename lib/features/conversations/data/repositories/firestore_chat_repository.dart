import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/media_upload_service.dart';
import '../../../../core/services/push_service.dart';
import '../../domain/chat_helpers.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/repositories/chat_repository.dart';

class FirestoreChatRepository implements ChatRepository {
  final FirebaseFirestore _firestore;
  final MediaUploadService _mediaUploads;
  final PushService _push;

  FirestoreChatRepository(this._firestore, this._mediaUploads, this._push);

  CollectionReference<Map<String, dynamic>> get _conversations =>
      _firestore.collection('conversations');

  CollectionReference<Map<String, dynamic>> _messages(String conversationId) =>
      _conversations.doc(conversationId).collection('messages');

  @override
  Stream<List<Conversation>> watchConversations(String uid) {
    // No orderBy: arrayContains + orderBy would need a composite index.
    // A personal app has few conversations, so sort client-side.
    return _conversations
        .where('memberIds', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
          final list = snapshot.docs
              .map((doc) => Conversation.fromMap(doc.id, doc.data()))
              .toList();
          list.sort((a, b) {
            final aTime = a.lastMessageAt ?? a.createdAt;
            final bTime = b.lastMessageAt ?? b.createdAt;
            return bTime.compareTo(aTime);
          });
          return list;
        });
  }

  @override
  Stream<Conversation?> watchConversation(String conversationId) {
    return _conversations.doc(conversationId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : Conversation.fromMap(doc.id, data);
    });
  }

  @override
  Stream<List<Message>> watchMessages(String conversationId) {
    return _messages(conversationId)
        .orderBy('createdAt', descending: true)
        .limit(AppConstants.messagePageSize)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => Message.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  @override
  Future<String> openDirectConversation({
    required String myUid,
    required String otherUid,
  }) async {
    final id = directConversationId(myUid, otherUid);
    final ref = _conversations.doc(id);
    // Query by membership instead of doc.get(): under strict Firestore rules
    // (`request.auth.uid in resource.data.memberIds`), getting a non-existent
    // document fails with permission-denied because `resource` is null.
    final existing = await _conversations
        .where('memberIds', arrayContains: myUid)
        .get();
    final alreadyExists = existing.docs.any((doc) => doc.id == id);
    if (!alreadyExists) {
      final conversation = Conversation(
        id: id,
        type: ConversationType.direct,
        memberIds: [myUid, otherUid],
        createdBy: myUid,
        createdAt: DateTime.now(),
      );
      await ref.set(conversation.toMap());
    }
    return id;
  }

  @override
  Future<String> createGroup({
    required String creatorUid,
    required String name,
    required List<String> memberIds,
  }) async {
    final ref = _conversations.doc();
    final members = <String>{creatorUid, ...memberIds}.toList();
    final conversation = Conversation(
      id: ref.id,
      type: ConversationType.group,
      name: name.trim(),
      memberIds: members,
      createdBy: creatorUid,
      createdAt: DateTime.now(),
    );
    await ref.set(conversation.toMap());
    return ref.id;
  }

  /// Writes the message and updates the conversation summary (last
  /// message + unread counts) in one transaction, then notifies the
  /// other members by push (best-effort, fire-and-forget).
  Future<void> _postMessage(Conversation conversation, Message message) async {
    final conversationRef = _conversations.doc(conversation.id);
    final messageRef = _messages(conversation.id).doc();
    final messageMap = message.toMap()
      ..['createdAt'] = FieldValue.serverTimestamp();

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(conversationRef);
      final current = snapshot.data() == null
          ? conversation
          : Conversation.fromMap(snapshot.id, snapshot.data()!);
      transaction.set(messageRef, messageMap);
      transaction.update(conversationRef, <String, dynamic>{
        'lastMessage': messagePreview(message),
        'lastMessageType': message.type.name,
        'lastSenderId': message.senderId,
        'lastMessageAt': FieldValue.serverTimestamp(),
        'unreadCounts': unreadAfterSend(
          current.unreadCounts,
          current.memberIds,
          message.senderId,
        ),
      });
    });

    final preview = messagePreview(message);
    unawaited(
      _push.sendMessageNotification(
        recipientUids: conversation.memberIds
            .where((uid) => uid != message.senderId)
            .toList(),
        title: conversation.isGroup
            ? (conversation.name ?? 'Group')
            : message.senderName,
        body: conversation.isGroup
            ? '${message.senderName}: $preview'
            : preview,
        data: <String, String>{
          'type': 'chat_message',
          'conversationId': conversation.id,
        },
      ),
    );
  }

  @override
  Future<void> sendText({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required String text,
    ReplyInfo? reply,
  }) {
    return _postMessage(
      conversation,
      Message(
        id: '',
        senderId: senderId,
        senderName: senderName,
        type: MessageType.text,
        text: text.trim(),
        replyToId: reply?.replyToId,
        replyToSenderName: reply?.replyToSenderName,
        replyToPreview: reply?.replyToPreview,
        createdAt: DateTime.now(),
      ),
    );
  }

  /// Upload [file] to Cloudinary (grouped under the conversation's
  /// folder) and return the hosted URL stored on the message.
  Future<String> _uploadMedia(String conversationId, File file) {
    return _mediaUploads.upload(file, folder: 'chat_media/$conversationId');
  }

  @override
  Future<void> sendImage({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required File file,
    ReplyInfo? reply,
  }) async {
    final url = await _uploadMedia(conversation.id, file);
    await _postMessage(
      conversation,
      Message(
        id: '',
        senderId: senderId,
        senderName: senderName,
        type: MessageType.image,
        mediaUrl: url,
        replyToId: reply?.replyToId,
        replyToSenderName: reply?.replyToSenderName,
        replyToPreview: reply?.replyToPreview,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> sendVoice({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required File file,
    required int durationMs,
    ReplyInfo? reply,
  }) async {
    final url = await _uploadMedia(conversation.id, file);
    await _postMessage(
      conversation,
      Message(
        id: '',
        senderId: senderId,
        senderName: senderName,
        type: MessageType.voice,
        mediaUrl: url,
        durationMs: durationMs,
        replyToId: reply?.replyToId,
        replyToSenderName: reply?.replyToSenderName,
        replyToPreview: reply?.replyToPreview,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> sendGif({
    required Conversation conversation,
    required String senderId,
    required String senderName,
    required String gifUrl,
    ReplyInfo? reply,
  }) {
    return _postMessage(
      conversation,
      Message(
        id: '',
        senderId: senderId,
        senderName: senderName,
        type: MessageType.gif,
        mediaUrl: gifUrl,
        replyToId: reply?.replyToId,
        replyToSenderName: reply?.replyToSenderName,
        replyToPreview: reply?.replyToPreview,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> toggleReaction(
    String conversationId,
    String messageId,
    String uid,
    String emoji,
  ) async {
    final ref = _messages(conversationId).doc(messageId);
    final snapshot = await ref.get();
    final data = snapshot.data();
    if (data == null) return;
    final current = Message.fromMap(snapshot.id, data).reactions[uid];
    await ref.update(<String, dynamic>{
      'reactions.$uid': current == emoji ? FieldValue.delete() : emoji,
    });
  }

  @override
  Future<void> markConversationRead(String conversationId, String uid) async {
    final snapshot = await _messages(conversationId)
        .orderBy('createdAt', descending: true)
        .limit(AppConstants.messagePageSize)
        .get();
    final batch = _firestore.batch();
    for (final doc in snapshot.docs) {
      final message = Message.fromMap(doc.id, doc.data());
      if (message.senderId == uid) continue;
      if (message.status == MessageStatus.read &&
          message.readBy.contains(uid)) {
        continue;
      }
      batch.update(doc.reference, <String, dynamic>{
        'status': MessageStatus.read.name,
        'readBy': FieldValue.arrayUnion([uid]),
      });
    }
    batch.update(_conversations.doc(conversationId), <String, dynamic>{
      'unreadCounts.$uid': 0,
    });
    await batch.commit();
  }

  @override
  Future<void> markConversationDelivered(
    String conversationId,
    String uid,
  ) async {
    final snapshot = await _messages(conversationId)
        .orderBy('createdAt', descending: true)
        .limit(AppConstants.messagePageSize)
        .get();
    final batch = _firestore.batch();
    var hasUpdates = false;
    for (final doc in snapshot.docs) {
      final message = Message.fromMap(doc.id, doc.data());
      if (message.senderId == uid) continue;
      if (message.status == MessageStatus.sent) {
        batch.update(doc.reference, <String, dynamic>{
          'status': MessageStatus.delivered.name,
        });
        hasUpdates = true;
      }
    }
    if (hasUpdates) await batch.commit();
  }

  @override
  Future<void> deleteMessage(String conversationId, Message message) {
    return _messages(conversationId).doc(message.id).update(<String, dynamic>{
      'isDeleted': true,
      'text': '',
      'mediaUrl': null,
    });
  }
}
