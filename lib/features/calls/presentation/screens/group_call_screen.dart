import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../conversations/presentation/providers/chat_providers.dart';
import '../../../users/presentation/providers/user_providers.dart';
import '../../data/group_call_service.dart';
import '../providers/call_providers.dart';

/// Group audio call screen: joins the conversation's call room and shows
/// everyone in it. Mesh WebRTC — see [GroupCallService].
class GroupCallScreen extends ConsumerStatefulWidget {
  final String conversationId;

  const GroupCallScreen({super.key, required this.conversationId});

  @override
  ConsumerState<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends ConsumerState<GroupCallScreen> {
  late final GroupCallService _service;
  List<String> _participants = const [];
  bool _muted = false;
  bool _speakerOn = true;
  bool _joining = true;
  bool _left = false;
  String? _error;

  String get _myUid => ref.read(currentUidProvider) ?? '';

  @override
  void initState() {
    super.initState();
    _service = GroupCallService(
      ref.read(firestoreProvider),
      conversationId: widget.conversationId,
      myUid: _myUid,
    );
    _join();
  }

  Future<void> _join() async {
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      if (mounted) {
        setState(() {
          _joining = false;
          _error = 'Microphone permission is needed for group calls.';
        });
      }
      return;
    }

    // Enforce the mesh cap before joining: a full room rejects newcomers
    // (people already in the room may rejoin).
    try {
      final room = await ref
          .read(callRepositoryProvider)
          .watchRoom(widget.conversationId)
          .first;
      if (room != null &&
          room.isActive &&
          room.participantIds.length >=
              AppConstants.maxGroupCallParticipants &&
          !room.participantIds.contains(_myUid)) {
        setState(() {
          _joining = false;
          _error = 'This call is full '
              '(${AppConstants.maxGroupCallParticipants} people max).';
        });
        return;
      }
    } catch (_) {
      // If the check fails, try joining anyway.
    }

    _service.onParticipantsChanged = (participants) {
      if (mounted) setState(() => _participants = participants);
    };
    _service.onRemoteStreamsChanged = (_) {
      if (mounted) setState(() {});
    };
    try {
      final participants = await _service.join();
      await _service.setSpeakerphone(true);
      if (mounted) {
        setState(() {
          _participants = participants;
          _joining = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _joining = false;
          _error = 'Could not join the call. Check your connection and '
              'microphone permission.';
        });
      }
    }
  }

  Future<void> _leave() async {
    if (_left) return;
    _left = true;
    await _service.leave();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    if (!_left) {
      _left = true;
      unawaited(_service.leave());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversation =
        ref.watch(conversationProvider(widget.conversationId)).valueOrNull;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(conversation?.name ?? 'Group call'),
          automaticallyImplyLeading: false,
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                _error ??
                    (_joining
                        ? 'Joining…'
                        : '${_participants.length} in this call · audio only'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _error != null
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            Expanded(
              child: _joining
                  ? const Center(child: CircularProgressIndicator())
                  : GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.1,
                      ),
                      itemCount: _participants.length,
                      itemBuilder: (context, index) =>
                          _ParticipantTile(uid: _participants[index]),
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 24, top: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CircleToggle(
                      icon: _muted ? Icons.mic_off : Icons.mic,
                      label: 'Mute',
                      active: _muted,
                      onPressed: () {
                        setState(() => _muted = !_muted);
                        _service.setMicrophoneMuted(_muted);
                      },
                    ),
                    _CircleToggle(
                      icon: _speakerOn ? Icons.volume_up : Icons.phone_in_talk,
                      label: 'Speaker',
                      active: _speakerOn,
                      onPressed: () {
                        setState(() => _speakerOn = !_speakerOn);
                        _service.setSpeakerphone(_speakerOn);
                      },
                    ),
                    _CircleToggle(
                      icon: Icons.call_end,
                      label: 'Leave',
                      active: false,
                      isEnd: true,
                      onPressed: _leave,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ParticipantTile extends ConsumerWidget {
  final String uid;

  const _ParticipantTile({required this.uid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final profile = ref.watch(userProfileProvider(uid)).valueOrNull;
    final isMe = ref.watch(currentUidProvider) == uid;
    return Card(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          UserAvatar(name: profile?.name ?? '?', radius: 30),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              isMe ? 'You' : (profile?.name ?? '…'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleToggle extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool isEnd;
  final VoidCallback onPressed;

  const _CircleToggle({
    required this.icon,
    required this.label,
    required this.active,
    this.isEnd = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = isEnd
        ? Colors.red
        : (active ? scheme.primary : scheme.surfaceContainerHighest);
    final foreground =
        isEnd ? Colors.white : (active ? scheme.onPrimary : scheme.onSurface);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: background,
          shape: const CircleBorder(),
          child: IconButton(
            icon: Icon(icon, color: foreground),
            iconSize: 26,
            onPressed: onPressed,
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
