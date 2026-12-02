import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../users/presentation/providers/user_providers.dart';
import '../../domain/entities/conversation.dart';
import '../providers/chat_providers.dart';

/// Home screen: all my conversations, most recent first, with unread
/// badges. Also marks messages as "delivered" once they reach this
/// phone (the recipient-side half of the tick system).
class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  /// conversationId:lastMessageAt keys already marked delivered, so the
  /// listener below does not re-run the write on every rebuild.
  final Set<String> _deliveredMarked = {};

  void _markDelivered(List<Conversation> conversations, String myUid) {
    final repo = ref.read(chatRepositoryProvider);
    for (final conversation in conversations) {
      if (conversation.lastSenderId == null ||
          conversation.lastSenderId == myUid ||
          conversation.unreadFor(myUid) == 0) {
        continue;
      }
      final key =
          '${conversation.id}:${conversation.lastMessageAt?.millisecondsSinceEpoch}';
      if (_deliveredMarked.add(key)) {
        repo
            .markConversationDelivered(conversation.id, myUid)
            .catchError((_) {});
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final myUid = ref.watch(currentUidProvider);
    final conversations = ref.watch(conversationsProvider);
    final myProfile = ref.watch(currentProfileProvider).valueOrNull;

    ref.listen(conversationsProvider, (previous, next) {
      final uid = myUid;
      if (uid == null) return;
      next.whenData((list) => _markDelivered(list, uid));
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chirkut'),
        actions: [
          IconButton(
            icon: const Icon(Icons.group_add_outlined),
            tooltip: 'New group',
            onPressed: () => context.push('/groups/new'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              icon: UserAvatar(
                name: myProfile?.name ?? 'Me',
                photoUrl: myProfile?.photoUrl,
                radius: 16,
              ),
              tooltip: 'Profile',
              onPressed: () => context.push('/profile'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/users'),
        tooltip: 'New chat',
        child: const Icon(Icons.chat_outlined),
      ),
      body: conversations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Something went wrong: $error')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No chats yet.\nTap the chat button below to find a '
                  'friend and send your first chirkut.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (context, _) =>
                const Divider(height: 1, indent: 84),
            itemBuilder: (context, index) => _ConversationTile(
              conversation: list[index],
              myUid: myUid ?? '',
            ),
          );
        },
      ),
    );
  }
}

class _ConversationTile extends ConsumerWidget {
  final Conversation conversation;
  final String myUid;

  const _ConversationTile({required this.conversation, required this.myUid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final unread = conversation.unreadFor(myUid);
    final isMine = conversation.lastSenderId == myUid;

    String title;
    Widget leading;
    String? subtitlePrefix;

    if (conversation.isGroup) {
      title = conversation.name ?? 'Group';
      leading = CircleAvatar(
        radius: 26,
        backgroundColor: theme.colorScheme.primaryContainer,
        child: Icon(Icons.group, color: theme.colorScheme.onPrimaryContainer),
      );
      if (isMine) subtitlePrefix = 'You: ';
    } else {
      final otherId = conversation.otherMemberId(myUid);
      final other = otherId == null
          ? null
          : ref.watch(userProfileProvider(otherId)).valueOrNull;
      title = other?.name ?? 'Chat';
      leading = UserAvatar(
        name: title,
        photoUrl: other?.photoUrl,
        radius: 26,
        isOnline: other?.isOnline,
      );
    }

    final preview = conversation.lastMessage ?? '';
    final time = conversation.lastMessageAt;

    return ListTile(
      leading: leading,
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      subtitle: Row(
        children: [
          if (isMine && !conversation.isGroup)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                conversation.lastMessage == null
                    ? Icons.check
                    : Icons.done_all,
                size: 15,
                color: Colors.grey,
              ),
            ),
          Expanded(
            child: Text(
              '${subtitlePrefix ?? ''}$preview',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.normal,
                color: unread > 0
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (time != null)
            Text(
              Formatters.chatListTime(time),
              style: theme.textTheme.labelSmall?.copyWith(
                color: unread > 0
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: unread > 0 ? FontWeight.w700 : null,
              ),
            ),
          const SizedBox(height: 4),
          if (unread > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$unread',
                style: TextStyle(
                  color: theme.colorScheme.onPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      onTap: () => context.push('/chats/${conversation.id}'),
    );
  }
}
