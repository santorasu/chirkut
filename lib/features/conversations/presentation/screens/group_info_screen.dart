import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../users/presentation/providers/user_providers.dart';
import '../providers/chat_providers.dart';

/// Group details: name, creation date and the member list.
class GroupInfoScreen extends ConsumerWidget {
  final String conversationId;

  const GroupInfoScreen({super.key, required this.conversationId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final conversation =
        ref.watch(conversationProvider(conversationId)).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Group info')),
      body: conversation == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                const SizedBox(height: 24),
                Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.group,
                      size: 40,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  conversation.name ?? 'Group',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '${conversation.memberIds.length} members · created '
                  '${Formatters.chatListTime(conversation.createdAt)}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                ...conversation.memberIds.map(
                  (uid) => _MemberTile(
                    uid: uid,
                    isCreator: uid == conversation.createdBy,
                  ),
                ),
              ],
            ),
    );
  }
}

class _MemberTile extends ConsumerWidget {
  final String uid;
  final bool isCreator;

  const _MemberTile({required this.uid, required this.isCreator});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(userProfileProvider(uid)).valueOrNull;
    if (profile == null) {
      return const ListTile(
        leading: CircleAvatar(child: Icon(Icons.person_outline)),
        title: Text('…'),
      );
    }
    return ListTile(
      leading: UserAvatar(
        name: profile.name,
        photoUrl: profile.photoUrl,
        isOnline: profile.isOnline,
      ),
      title: Text(profile.name),
      subtitle: Text(
        profile.isOnline
            ? 'Online'
            : (profile.lastSeen != null
                ? Formatters.lastSeen(profile.lastSeen!)
                : profile.email),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: isCreator
          ? const Chip(label: Text('Creator'), visualDensity: VisualDensity.compact)
          : null,
    );
  }
}
