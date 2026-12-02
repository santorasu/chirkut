import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/widgets/user_avatar.dart';
import '../../../users/presentation/providers/user_providers.dart';
import '../../domain/entities/call_session.dart';
import '../providers/call_providers.dart';
import 'direct_call_screen.dart';

final _watchedCallProvider =
    StreamProvider.family<CallSession?, String>((ref, callId) {
  return ref.watch(callRepositoryProvider).watchCall(callId);
});

/// Full-screen "incoming call" prompt with accept / decline.
class IncomingCallScreen extends ConsumerStatefulWidget {
  final CallSession session;

  const IncomingCallScreen({super.key, required this.session});

  @override
  ConsumerState<IncomingCallScreen> createState() =>
      _IncomingCallScreenState();
}

class _IncomingCallScreenState extends ConsumerState<IncomingCallScreen> {
  bool _leaving = false;
  bool _accepting = false;

  Future<void> _decline() async {
    if (_leaving || _accepting) return;
    _leaving = true;
    try {
      await ref.read(callRepositoryProvider).declineCall(widget.session.id);
    } catch (_) {}
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _accept() async {
    if (_leaving || _accepting) return;
    _accepting = true;
    try {
      final mic = await Permission.microphone.request();
      if (!mic.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Microphone permission is needed to answer.'),
            ),
          );
        }
        return;
      }
      if (widget.session.isVideo) {
        final camera = await Permission.camera.request();
        if (!camera.isGranted) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Camera permission is needed for video calls.'),
              ),
            );
          }
          return;
        }
      }
      if (!mounted || _leaving) return;
      context.pushReplacement(
        '/call/active',
        extra: DirectCallArgs.fromSession(widget.session),
      );
    } finally {
      _accepting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = widget.session;

    // If the caller hangs up while this screen is open, leave.
    ref.listen(_watchedCallProvider(session.id), (previous, next) {
      final current = next.valueOrNull;
      if (current != null &&
          current.status != CallStatus.ringing &&
          !_leaving &&
          mounted) {
        _leaving = true;
        Navigator.of(context).pop();
      }
    });

    final caller =
        ref.watch(userProfileProvider(session.callerId)).valueOrNull;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _decline();
      },
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                UserAvatar(
                  name: caller?.name ?? session.callerName,
                  photoUrl: caller?.photoUrl,
                  radius: 56,
                ),
                const SizedBox(height: 20),
                Text(
                  caller?.name ?? session.callerName,
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  session.isVideo
                      ? 'Incoming video call…'
                      : 'Incoming voice call…',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RoundAction(
                      icon: Icons.call_end,
                      label: 'Decline',
                      color: Colors.red,
                      onPressed: _decline,
                    ),
                    _RoundAction(
                      icon: session.isVideo ? Icons.videocam : Icons.call,
                      label: 'Accept',
                      color: Colors.green,
                      onPressed: _accept,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  const _RoundAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: color,
          shape: const CircleBorder(),
          child: IconButton(
            icon: Icon(icon, color: Colors.white),
            iconSize: 30,
            padding: const EdgeInsets.all(16),
            onPressed: onPressed,
          ),
        ),
        const SizedBox(height: 8),
        Text(label),
      ],
    );
  }
}
