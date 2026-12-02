import 'package:flutter/foundation.dart';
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
import '../../features/conversations/presentation/screens/chat_list_screen.dart';
import '../../features/conversations/presentation/screens/chat_screen.dart';
import '../../features/conversations/presentation/screens/create_group_screen.dart';
import '../../features/conversations/presentation/screens/group_info_screen.dart';
import '../../features/users/presentation/screens/profile_screen.dart';
import '../../features/users/presentation/screens/users_directory_screen.dart';
import '../providers/core_providers.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final firebaseReady = ref.watch(firebaseReadyProvider);

  // Refresh the router whenever the signed-in user changes.
  final refresh = ValueNotifier<int>(0);
  ref.onDispose(refresh.dispose);
  if (firebaseReady) {
    ref.listen(authStateProvider, (_, _) => refresh.value++);
  }

  return GoRouter(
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
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/chats',
        builder: (context, state) => const ChatListScreen(),
      ),
      GoRoute(
        path: '/chats/:conversationId',
        builder: (context, state) => ChatScreen(
          conversationId: state.pathParameters['conversationId']!,
        ),
      ),
      GoRoute(
        path: '/users',
        builder: (context, state) => const UsersDirectoryScreen(),
      ),
      GoRoute(
        path: '/groups/new',
        builder: (context, state) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: '/groups/:conversationId/info',
        builder: (context, state) => GroupInfoScreen(
          conversationId: state.pathParameters['conversationId']!,
        ),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/call/incoming',
        builder: (context, state) => IncomingCallScreen(
          session: state.extra! as CallSession,
        ),
      ),
      GoRoute(
        path: '/call/active',
        builder: (context, state) => DirectCallScreen(
          args: state.extra! as DirectCallArgs,
        ),
      ),
      GoRoute(
        path: '/group-call/:conversationId',
        builder: (context, state) => GroupCallScreen(
          conversationId: state.pathParameters['conversationId']!,
        ),
      ),
    ],
  );
});
