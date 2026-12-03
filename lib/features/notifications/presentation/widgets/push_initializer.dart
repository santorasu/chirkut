import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../auth/presentation/providers/auth_providers.dart';

/// App-wide wrapper that registers this device for push notifications
/// whenever a user is signed in (permission + FCM token + foreground
/// display — see [PushService]). Token removal on logout happens in the
/// profile/settings screen, before sign-out. Never throws.
class PushInitializer extends ConsumerStatefulWidget {
  final Widget child;

  const PushInitializer({super.key, required this.child});

  @override
  ConsumerState<PushInitializer> createState() => _PushInitializerState();
}

class _PushInitializerState extends ConsumerState<PushInitializer> {
  String? _initializedUid;

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(firebaseReadyProvider)) return widget.child;
    final uid = ref.watch(currentUidProvider);
    if (uid != null && uid != _initializedUid) {
      _initializedUid = uid;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(pushServiceProvider).initialize(uid);
      });
    }
    if (uid == null) _initializedUid = null;
    return widget.child;
  }
}
