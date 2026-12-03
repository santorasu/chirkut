import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/repositories/firestore_chat_repository.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/repositories/chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return FirestoreChatRepository(
    ref.watch(firestoreProvider),
    ref.watch(mediaUploadServiceProvider),
    ref.watch(pushServiceProvider),
  );
});

/// The signed-in user's conversations, most recent first.
final conversationsProvider = StreamProvider<List<Conversation>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const []);
  return ref.watch(chatRepositoryProvider).watchConversations(uid);
});

/// One conversation, live.
final conversationProvider = StreamProvider.family<Conversation?, String>((
  ref,
  conversationId,
) {
  return ref.watch(chatRepositoryProvider).watchConversation(conversationId);
});

/// Messages of one conversation, newest first.
final messagesProvider = StreamProvider.family<List<Message>, String>((
  ref,
  conversationId,
) {
  return ref.watch(chatRepositoryProvider).watchMessages(conversationId);
});

/// Total unread badge count across all conversations.
final totalUnreadProvider = Provider<int>((ref) {
  final uid = ref.watch(currentUidProvider);
  final conversations = ref.watch(conversationsProvider).valueOrNull;
  if (uid == null || conversations == null) return 0;
  return conversations.fold(0, (sum, c) => sum + c.unreadFor(uid));
});
