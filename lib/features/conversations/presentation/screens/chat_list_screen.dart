import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../users/domain/entities/user_profile.dart';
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

  Future<void> _openDirectChat(UserProfile other) async {
    final myUid = ref.read(currentUidProvider);
    if (myUid == null) return;
    try {
      final id = await ref
          .read(chatRepositoryProvider)
          .openDirectConversation(myUid: myUid, otherUid: other.uid);
      if (mounted) context.push('/chats/$id');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the chat. Try again.')),
        );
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
              tooltip: 'Settings',
              onPressed: () => context.go('/profile'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.go('/users'),
        tooltip: 'New chat',
        child: const Icon(Icons.chat_outlined),
      ),
      body: conversations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Something went wrong: $error')),
        data: (list) {
          return Column(
            children: [
              _OnlineNowStrip(onTapUser: _openDirectChat),
              Expanded(
                child: list.isEmpty
                    ? _EmptyState(onFindPeople: () => context.go('/users'))
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (context, _) =>
                            const Divider(height: 1, indent: 92),
                        itemBuilder: (context, index) => _ConversationTile(
                          conversation: list[index],
                          myUid: myUid ?? '',
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Horizontal strip of people who are online right now; tapping one
/// opens (or starts) the 1-1 chat with them. Hidden when nobody is
/// online.
class _OnlineNowStrip extends ConsumerWidget {
  final void Function(UserProfile user) onTapUser;

  const _OnlineNowStrip({required this.onTapUser});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(allUsersProvider).valueOrNull;
    if (users == null) return const SizedBox.shrink();
    final online = users.where((user) => user.isOnline).toList();
    if (online.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            'Online now',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: online.length,
            separatorBuilder: (context, _) => const SizedBox(width: 4),
            itemBuilder: (context, index) {
              final user = online[index];
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onTapUser(user),
                child: SizedBox(
                  width: 72,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      UserAvatar(
                        name: user.name,
                        photoUrl: user.photoUrl,
                        radius: 26,
                        isOnline: true,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        user.name.split(' ').first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

/// Friendly placeholder shown when there are no conversations yet.
class _EmptyState extends StatelessWidget {
  final VoidCallback onFindPeople;

  const _EmptyState({required this.onFindPeople});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 72,
              color: theme.colorScheme.primary.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 16),
            Text('No chats yet', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Find a friend in People and send your first chirkut — '
              'a little note can start a big conversation.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onFindPeople,
              icon: const Icon(Icons.people_outline),
              label: const Text('Find people'),
            ),
          ],
        ),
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
        radius: 28,
        backgroundColor: theme.colorScheme.primaryContainer,
        child: Icon(
          Icons.group,
          size: 26,
          color: theme.colorScheme.onPrimaryContainer,
        ),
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
        radius: 28,
        isOnline: other?.isOnline,
      );
    }

    final preview = conversation.lastMessage ?? '';
    final time = conversation.lastMessageAt;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: leading,
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: unread > 0 ? FontWeight.w700 : FontWeight.w600,
          fontSize: 16,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          children: [
            if (isMine && !conversation.isGroup)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(
                  conversation.lastMessage == null
                      ? Icons.check
                      : Icons.done_all,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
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
          const SizedBox(height: 5),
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
