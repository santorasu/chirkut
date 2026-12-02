import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../providers/user_providers.dart';

/// Keeps the signed-in user's presence roughly accurate, best-effort:
///
/// * app in foreground → `users/{uid}.isOnline = true`
/// * app backgrounded / closed → `isOnline = false`, `lastSeen = now`
///
/// There is no server-side onDisconnect on the free plan, so a killed app
/// can leave a stale "online" behind; [UserProfile.lastSeen] is the
/// fallback signal. Never throws — presence must not break the app.
class PresenceObserver extends ConsumerStatefulWidget {
  final Widget child;

  const PresenceObserver({super.key, required this.child});

  @override
  ConsumerState<PresenceObserver> createState() => _PresenceObserverState();
}

class _PresenceObserverState extends ConsumerState<PresenceObserver>
    with WidgetsBindingObserver {
  String? _uid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _setPresence(bool online) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await ref
          .read(userRepositoryProvider)
          .setPresence(uid, online: online);
    } catch (_) {
      // Best effort only.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _setPresence(true);
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _setPresence(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(firebaseReadyProvider)) return widget.child;
    final uid = ref.watch(currentUidProvider);
    if (uid != _uid) {
      _uid = uid;
      if (uid != null &&
          WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed) {
        _setPresence(true);
      }
    }
    return widget.child;
  }
}
