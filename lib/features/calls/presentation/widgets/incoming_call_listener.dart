import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/providers/core_providers.dart';
import '../providers/call_providers.dart';

/// Wraps the whole signed-in app: when a 1-1 call starts ringing for me,
/// push the incoming-call screen (unless I am already in a call screen).
/// Each call id is shown at most once.
class IncomingCallListener extends ConsumerStatefulWidget {
  final Widget child;

  const IncomingCallListener({super.key, required this.child});

  @override
  ConsumerState<IncomingCallListener> createState() =>
      _IncomingCallListenerState();
}

class _IncomingCallListenerState extends ConsumerState<IncomingCallListener> {
  final Set<String> _shownCallIds = {};

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(firebaseReadyProvider)) return widget.child;

    ref.listen(incomingCallProvider, (previous, next) {
      final call = next.valueOrNull;
      if (call == null) return;
      if (!_shownCallIds.add(call.id)) return;
      final location =
          GoRouter.of(context).routeInformationProvider.value.uri.path;
      if (location.startsWith('/call') || location.startsWith('/group-call')) {
        return;
      }
      GoRouter.of(context).push('/call/incoming', extra: call);
    });

    return widget.child;
  }
}
