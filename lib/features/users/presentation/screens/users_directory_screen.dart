import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../conversations/presentation/providers/chat_providers.dart';
import '../../domain/entities/user_profile.dart';
import '../providers/user_providers.dart';

final _userSearchProvider =
    FutureProvider.family<List<UserProfile>, String>((ref, query) async {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return const [];
  return ref
      .watch(userRepositoryProvider)
      .searchUsers(query, excludeUid: uid);
});

/// Directory of all Chirkut users. Search by name or email, tap a person
/// to open (or start) the 1-1 conversation with them.
class UsersDirectoryScreen extends ConsumerStatefulWidget {
  const UsersDirectoryScreen({super.key});

  @override
  ConsumerState<UsersDirectoryScreen> createState() =>
      _UsersDirectoryScreenState();
}

class _UsersDirectoryScreenState extends ConsumerState<UsersDirectoryScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _opening = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openChat(UserProfile other) async {
    final myUid = ref.read(currentUidProvider);
    if (myUid == null || _opening) return;
    setState(() => _opening = true);
    try {
      final id = await ref.read(chatRepositoryProvider).openDirectConversation(
            myUid: myUid,
            otherUid: other.uid,
          );
      if (mounted) context.push('/chats/$id');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the chat. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(_userSearchProvider(_query));
    return Scaffold(
      appBar: AppBar(title: const Text('New chat')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search by name or email',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          Expanded(
            child: results.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Text('Something went wrong: $error'),
              ),
              data: (users) {
                if (users.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No users found. Friends appear here once they '
                        'create a Chirkut account.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final user = users[index];
                    return ListTile(
                      leading: UserAvatar(
                        name: user.name,
                        photoUrl: user.photoUrl,
                        isOnline: user.isOnline,
                      ),
                      title: Text(user.name),
                      subtitle: Text(
                        user.isOnline ? 'Online' : user.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => _openChat(user),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
