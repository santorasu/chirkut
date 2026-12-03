import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/providers/auth_providers.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/setup_notice_screen.dart';
import '../../features/calls/domain/entities/call_session.dart';
import '../../features/calls/presentation/screens/direct_call_screen.dart';
import '../../features/calls/presentation/screens/group_call_screen.dart';
import '../../features/calls/presentation/screens/incoming_call_screen.dart';
import '../../features/conversations/presentation/providers/chat_providers.dart';
import '../../features/conversations/presentation/screens/chat_list_screen.dart';
import '../../features/conversations/presentation/screens/chat_screen.dart';
import '../../features/conversations/presentation/screens/create_group_screen.dart';
import '../../features/conversations/presentation/screens/group_info_screen.dart';
import '../../features/users/presentation/screens/profile_screen.dart';
import '../../features/users/presentation/screens/users_directory_screen.dart';
import '../providers/core_providers.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

final routerProvider = Provider<GoRouter>((ref) {
  final firebaseReady = ref.watch(firebaseReadyProvider);

  // Refresh the router whenever the signed-in user changes.
  final refresh = ValueNotifier<int>(0);
  ref.onDispose(refresh.dispose);
  if (firebaseReady) {
    ref.listen(authStateProvider, (_, _) => refresh.value++);
  }

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/chats',
    refreshListenable: refresh,
    redirect: (context, state) {
      final location = state.matchedLocation;

      // Firebase not configured: everything goes to the setup notice.
      if (!firebaseReady) {
        return location == '/setup' ? null : '/setup';
      }

      final user = ref.read(authStateProvider).valueOrNull;
      final loggedIn = user != null;
      final onAuthScreen = location == '/login' || location == '/register';

      if (!loggedIn) {
        return onAuthScreen ? null : '/login';
      }
      if (onAuthScreen || location == '/setup') {
        return '/chats';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/setup',
        builder: (context, state) => const SetupNoticeScreen(),
      ),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      // Main shell: bottom navigation with Chats / People / Settings.
      // Each branch keeps its own navigation stack; detail screens
      // (a chat, group creation, calls…) live outside the shell on the
      // root navigator so they cover the bottom bar.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            _HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/chats',
                builder: (context, state) => const ChatListScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/users',
                builder: (context, state) => const UsersDirectoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/chats/:conversationId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            ChatScreen(conversationId: state.pathParameters['conversationId']!),
      ),
      GoRoute(
        path: '/groups/new',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: '/groups/:conversationId/info',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => GroupInfoScreen(
          conversationId: state.pathParameters['conversationId']!,
        ),
      ),
      GoRoute(
        path: '/call/incoming',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            IncomingCallScreen(session: state.extra! as CallSession),
      ),
      GoRoute(
        path: '/call/active',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            DirectCallScreen(args: state.extra! as DirectCallArgs),
      ),
      GoRoute(
        path: '/group-call/:conversationId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => GroupCallScreen(
          conversationId: state.pathParameters['conversationId']!,
        ),
      ),
    ],
  );
});

/// The bottom-navigation shell hosting the three main branches.
class _HomeShell extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;

  const _HomeShell({required this.navigationShell});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(totalUnreadProvider);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: const Icon(Icons.chat_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: unread > 0,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: const Icon(Icons.chat),
            ),
            label: 'Chats',
          ),
          const NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'People',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
