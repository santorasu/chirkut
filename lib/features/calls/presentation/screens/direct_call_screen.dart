import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../../../core/providers/core_providers.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../users/presentation/providers/user_providers.dart';
import '../../data/direct_call_service.dart';
import '../../domain/entities/call_session.dart';

/// Route arguments for [DirectCallScreen].
class DirectCallArgs {
  final bool isCaller;

  /// Callee side only: the ringing session that was accepted.
  final CallSession? session;

  final String peerId;
  final String peerName;
  final String conversationId;
  final CallKind kind;

  const DirectCallArgs._({
    required this.isCaller,
    required this.session,
    required this.peerId,
    required this.peerName,
    required this.conversationId,
    required this.kind,
  });

  factory DirectCallArgs.caller({
    required String peerId,
    required String peerName,
    required String conversationId,
    required CallKind kind,
  }) {
    return DirectCallArgs._(
      isCaller: true,
      session: null,
      peerId: peerId,
      peerName: peerName,
      conversationId: conversationId,
      kind: kind,
    );
  }

  factory DirectCallArgs.fromSession(CallSession session) {
    return DirectCallArgs._(
      isCaller: false,
      session: session,
      peerId: session.callerId,
      peerName: session.callerName,
      conversationId: session.conversationId,
      kind: session.kind,
    );
  }
}

/// In-call screen for 1-1 audio/video calls. The caller side creates the
/// call on entry; the callee side arrives here after accepting.
class DirectCallScreen extends ConsumerStatefulWidget {
  final DirectCallArgs args;

  const DirectCallScreen({super.key, required this.args});

  @override
  ConsumerState<DirectCallScreen> createState() => _DirectCallScreenState();
}

class _DirectCallScreenState extends ConsumerState<DirectCallScreen> {
  late final DirectCallService _service;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  String? _callId;
  bool _connected = false;
  bool _muted = false;
  bool _speakerOn = false;
  bool _finished = false;
  String _statusText = 'Calling…';
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  bool get _isVideo => widget.args.kind == CallKind.video;

  @override
  void initState() {
    super.initState();
    _service = DirectCallService(ref.read(firestoreProvider));
    _speakerOn = _isVideo;
    _init();
  }

  Future<void> _init() async {
    try {
      await _localRenderer.initialize();
      await _remoteRenderer.initialize();
      if (!mounted) return;

      _service.onLocalStream = (stream) {
        if (!mounted) return;
        _localRenderer.srcObject = stream;
        setState(() {});
      };
      _service.onRemoteStream = (stream) {
        if (!mounted) return;
        _remoteRenderer.srcObject = stream;
        if (!_connected) {
          setState(() {
            _connected = true;
            _statusText = 'Connected';
          });
          _startTimer();
        }
      };
      _service.onCallFinished = (status) {
        if (!mounted || _finished) return;
        _finished = true;
        setState(() {
          _statusText =
              status == CallStatus.declined ? 'Call declined' : 'Call ended';
        });
        Future.delayed(const Duration(milliseconds: 600), () {
          if (mounted) Navigator.of(context).pop();
        });
      };

      final myUid = ref.read(currentUidProvider) ?? '';
      final myName = ref.read(currentProfileProvider).valueOrNull?.name ?? '';
      if (widget.args.isCaller) {
        final session = await _service.startCall(
          callerId: myUid,
          callerName: myName,
          calleeId: widget.args.peerId,
          calleeName: widget.args.peerName,
          conversationId: widget.args.conversationId,
          kind: widget.args.kind,
        );
        _callId = session.id;
        if (mounted) setState(() => _statusText = 'Ringing…');
      } else {
        _callId = widget.args.session!.id;
        await _service.acceptCall(widget.args.session!);
        if (mounted) {
          setState(() {
            _connected = true;
            _statusText = 'Connected';
          });
          _startTimer();
        }
      }
      if (!mounted) return;
      await _service.setSpeakerphone(_speakerOn);
    } catch (_) {
      if (mounted && !_finished) {
        setState(() => _statusText = 'Call failed');
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not start the call. Check your '
                'connection and permissions.'),
          ),
        );
      }
    }
  }

  void _startTimer() {
    _timer?.cancel();
    final start = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _elapsed = DateTime.now().difference(start));
      }
    });
  }

  Future<void> _endCall() async {
    if (_finished) return;
    _finished = true;
    final callId = _callId;
    if (callId != null) {
      await _service.hangUp(callId);
    } else {
      await _service.dispose();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _localRenderer.srcObject = null;
    _remoteRenderer.srcObject = null;
    _service.dispose();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _endCall();
      },
      child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Remote video (or avatar backdrop for audio calls).
          Positioned.fill(
            child: _isVideo && _connected
                ? RTCVideoView(
                    _remoteRenderer,
                    objectFit:
                        RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                : Container(
                    color: theme.colorScheme.surface,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          UserAvatar(
                            name: widget.args.peerName,
                            radius: 52,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            widget.args.peerName,
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _connected
                                ? Formatters.duration(_elapsed)
                                : _statusText,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          // Local preview (video calls).
          if (_isVideo)
            Positioned(
              top: 48,
              right: 16,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 110,
                  height: 150,
                  child: RTCVideoView(
                    _localRenderer,
                    mirror: true,
                    objectFit:
                        RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              ),
            ),
          // Name/status overlay for video calls.
          if (_isVideo)
            Positioned(
              top: 48,
              left: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.args.peerName,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(color: Colors.white),
                  ),
                  Text(
                    _connected
                        ? Formatters.duration(_elapsed)
                        : _statusText,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: Colors.white70),
                  ),
                ],
              ),
            ),
          // Controls.
          Positioned(
            left: 0,
            right: 0,
            bottom: 36,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _ControlButton(
                  icon: _muted ? Icons.mic_off : Icons.mic,
                  label: 'Mute',
                  active: _muted,
                  onPressed: () {
                    setState(() => _muted = !_muted);
                    _service.setMicrophoneMuted(_muted);
                  },
                ),
                _ControlButton(
                  icon: _speakerOn ? Icons.volume_up : Icons.phone_in_talk,
                  label: 'Speaker',
                  active: _speakerOn,
                  onPressed: () {
                    setState(() => _speakerOn = !_speakerOn);
                    _service.setSpeakerphone(_speakerOn);
                  },
                ),
                if (_isVideo)
                  _ControlButton(
                    icon: Icons.cameraswitch_outlined,
                    label: 'Flip',
                    active: false,
                    onPressed: () => _service.switchCamera(),
                  ),
                _ControlButton(
                  icon: Icons.call_end,
                  label: 'End',
                  active: false,
                  isEnd: true,
                  onPressed: _endCall,
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool isEnd;
  final VoidCallback onPressed;

  const _ControlButton({
    required this.icon,
    required this.label,
    required this.active,
    this.isEnd = false,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final background = isEnd
        ? Colors.red
        : (active ? Colors.white : Colors.white24);
    final foreground = isEnd ? Colors.white : (active ? Colors.black : Colors.white);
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
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
      ],
    );
  }
}
