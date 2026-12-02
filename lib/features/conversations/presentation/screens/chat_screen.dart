import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../calls/domain/entities/call_session.dart';
import '../../../calls/presentation/providers/call_providers.dart';
import '../../../calls/presentation/screens/direct_call_screen.dart';
import '../../../users/domain/entities/user_profile.dart';
import '../../../users/presentation/providers/user_providers.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../providers/chat_providers.dart';
import '../widgets/message_bubble.dart';

/// One conversation: realtime messages, text/photo/voice composer,
/// call buttons, and mark-as-read bookkeeping.
class ChatScreen extends ConsumerStatefulWidget {
  final String conversationId;

  const ChatScreen({super.key, required this.conversationId});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _textController = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();
  final ImagePicker _imagePicker = ImagePicker();

  bool _sendingMedia = false;
  bool _isRecording = false;
  Duration _recordElapsed = Duration.zero;
  DateTime? _recordStartedAt;
  Timer? _recordTimer;

  String get _myUid => ref.read(currentUidProvider) ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _markRead();
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _recordTimer?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _markRead() async {
    final uid = _myUid;
    if (uid.isEmpty) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .markConversationRead(widget.conversationId, uid);
    } catch (_) {
      // Best effort; the next snapshot will retry.
    }
  }

  // ---------------------------------------------------------------------
  // Sending

  Future<void> _sendText(Conversation conversation) async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    final profile = ref.read(currentProfileProvider).valueOrNull;
    _textController.clear();
    try {
      await ref.read(chatRepositoryProvider).sendText(
            conversation: conversation,
            senderId: _myUid,
            senderName: profile?.name ?? '',
            text: text,
          );
    } catch (_) {
      _showError('Could not send the message.');
    }
  }

  Future<void> _sendImage(Conversation conversation) async {
    final XFile? picked;
    try {
      picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 75,
        maxWidth: 1600,
      );
    } catch (_) {
      _showError('Could not open the photo gallery.');
      return;
    }
    if (picked == null || !mounted) return;
    final profile = ref.read(currentProfileProvider).valueOrNull;
    setState(() => _sendingMedia = true);
    try {
      await ref.read(chatRepositoryProvider).sendImage(
            conversation: conversation,
            senderId: _myUid,
            senderName: profile?.name ?? '',
            file: File(picked.path),
          );
    } catch (_) {
      _showError('Could not send the photo.');
    } finally {
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  Future<void> _startRecording() async {
    if (_isRecording) return;
    try {
      if (!await _recorder.hasPermission()) {
        _showError('Microphone permission is needed for voice messages.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: path,
      );
      if (!mounted) {
        await _recorder.stop();
        return;
      }
      _recordStartedAt = DateTime.now();
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted && _recordStartedAt != null) {
          setState(() {
            _recordElapsed = DateTime.now().difference(_recordStartedAt!);
          });
        }
      });
      setState(() {
        _isRecording = true;
        _recordElapsed = Duration.zero;
      });
    } catch (_) {
      _recordTimer?.cancel();
      if (mounted) {
        setState(() => _isRecording = false);
        _showError('Could not start voice recording.');
      }
    }
  }

  Future<void> _finishRecording(Conversation conversation,
      {required bool send}) async {
    _recordTimer?.cancel();
    String? path;
    try {
      path = await _recorder.stop();
    } catch (_) {
      path = null;
    }
    final durationMs = _recordElapsed.inMilliseconds;
    if (mounted) setState(() => _isRecording = false);
    if (!send || path == null) {
      if (path != null) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
      return;
    }
    final profile = ref.read(currentProfileProvider).valueOrNull;
    if (mounted) setState(() => _sendingMedia = true);
    try {
      await ref.read(chatRepositoryProvider).sendVoice(
            conversation: conversation,
            senderId: _myUid,
            senderName: profile?.name ?? '',
            file: File(path),
            durationMs: durationMs,
          );
    } catch (_) {
      _showError('Could not send the voice message.');
    } finally {
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  Future<void> _deleteMessage(Message message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete message?'),
        content: const Text(
          'It will be replaced with "This message was deleted" for '
          'everyone in this chat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref
          .read(chatRepositoryProvider)
          .deleteMessage(widget.conversationId, message);
    } catch (_) {
      _showError('Could not delete the message.');
    }
  }

  // ---------------------------------------------------------------------
  // Calls

  Future<bool> _requestCallPermissions(CallKind kind) async {
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) {
      _showError('Microphone permission is needed for calls.');
      return false;
    }
    if (kind == CallKind.video) {
      final camera = await Permission.camera.request();
      if (!camera.isGranted) {
        _showError('Camera permission is needed for video calls.');
        return false;
      }
    }
    return true;
  }

  Future<void> _startDirectCall(
    Conversation conversation,
    CallKind kind,
  ) async {
    final otherId = conversation.otherMemberId(_myUid);
    if (otherId == null) return;
    if (!await _requestCallPermissions(kind)) return;
    final other = ref.read(userProfileProvider(otherId)).valueOrNull;
    if (!mounted) return;
    context.push(
      '/call/active',
      extra: DirectCallArgs.caller(
        peerId: otherId,
        peerName: other?.name ?? 'Friend',
        conversationId: conversation.id,
        kind: kind,
      ),
    );
  }

  Future<void> _joinGroupCall(Conversation conversation) async {
    final room = ref.read(callRoomProvider(conversation.id)).valueOrNull;
    final participants = room?.participantIds ?? const <String>[];
    if (room != null &&
        room.isActive &&
        participants.length >= AppConstants.maxGroupCallParticipants &&
        !participants.contains(_myUid)) {
      _showError(
        'This group call is full '
        '(${AppConstants.maxGroupCallParticipants} people max).',
      );
      return;
    }
    if (!await _requestCallPermissions(CallKind.audio)) return;
    if (!mounted) return;
    context.push('/group-call/${conversation.id}');
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------
  // Build

  @override
  Widget build(BuildContext context) {
    final conversation =
        ref.watch(conversationProvider(widget.conversationId));
    final messages = ref.watch(messagesProvider(widget.conversationId));

    // New incoming messages while this chat is open count as read.
    ref.listen(messagesProvider(widget.conversationId), (previous, next) {
      next.whenData((list) {
        final hasUnread = list.any(
          (m) =>
              m.senderId != _myUid &&
              (m.status != MessageStatus.read || !m.readBy.contains(_myUid)),
        );
        if (hasUnread) _markRead();
      });
    });

    return conversation.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) =>
          Scaffold(body: Center(child: Text('Something went wrong: $error'))),
      data: (conv) {
        if (conv == null) {
          return const Scaffold(
            body: Center(child: Text('This conversation no longer exists.')),
          );
        }
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: _ChatHeader(conversation: conv, myUid: _myUid),
            actions: _actions(conv),
          ),
          body: Column(
            children: [
              if (conv.isGroup) _GroupCallBanner(conversation: conv),
              if (_sendingMedia) const LinearProgressIndicator(),
              Expanded(
                child: messages.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) =>
                      Center(child: Text('Something went wrong: $error')),
                  data: (list) => _MessageList(
                    messages: list,
                    myUid: _myUid,
                    isGroup: conv.isGroup,
                    onDelete: _deleteMessage,
                  ),
                ),
              ),
              _Composer(
                conversation: conv,
                textController: _textController,
                isRecording: _isRecording,
                recordElapsed: _recordElapsed,
                onSendText: () => _sendText(conv),
                onAttachImage: () => _sendImage(conv),
                onStartRecording: _startRecording,
                onCancelRecording: () =>
                    _finishRecording(conv, send: false),
                onSendRecording: () => _finishRecording(conv, send: true),
              ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _actions(Conversation conv) {
    if (conv.isGroup) {
      return [
        IconButton(
          icon: const Icon(Icons.call_outlined),
          tooltip: 'Group audio call',
          onPressed: () => _joinGroupCall(conv),
        ),
        IconButton(
          icon: const Icon(Icons.info_outline),
          tooltip: 'Group info',
          onPressed: () => context.push('/groups/${conv.id}/info'),
        ),
      ];
    }
    return [
      IconButton(
        icon: const Icon(Icons.call_outlined),
        tooltip: 'Voice call',
        onPressed: () => _startDirectCall(conv, CallKind.audio),
      ),
      IconButton(
        icon: const Icon(Icons.videocam_outlined),
        tooltip: 'Video call',
        onPressed: () => _startDirectCall(conv, CallKind.video),
      ),
    ];
  }
}

/// App bar title: avatar + name + presence (direct) or member count
/// (group).
class _ChatHeader extends ConsumerWidget {
  final Conversation conversation;
  final String myUid;

  const _ChatHeader({required this.conversation, required this.myUid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    if (conversation.isGroup) {
      return Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Icon(Icons.group,
                size: 18, color: theme.colorScheme.onPrimaryContainer),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  conversation.name ?? 'Group',
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${conversation.memberIds.length} members',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final otherId = conversation.otherMemberId(myUid);
    final UserProfile? other = otherId == null
        ? null
        : ref.watch(userProfileProvider(otherId)).valueOrNull;
    final subtitle = other == null
        ? ''
        : other.isOnline
            ? 'Online'
            : (other.lastSeen != null
                ? Formatters.lastSeen(other.lastSeen!)
                : 'Offline');
    return Row(
      children: [
        UserAvatar(
          name: other?.name ?? 'Chat',
          photoUrl: other?.photoUrl,
          radius: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                other?.name ?? 'Chat',
                style: theme.textTheme.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Group call in progress — tap to join" strip for group chats.
class _GroupCallBanner extends ConsumerWidget {
  final Conversation conversation;

  const _GroupCallBanner({required this.conversation});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final room = ref.watch(callRoomProvider(conversation.id)).valueOrNull;
    if (room == null || !room.isActive || room.participantIds.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.primaryContainer,
      child: InkWell(
        onTap: () => context.push('/group-call/${conversation.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.call, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Group audio call in progress · '
                  '${room.participantIds.length} in call — tap to join',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reversed message list with date separators. [messages] arrives
/// newest-first from the repository.
class _MessageList extends StatelessWidget {
  final List<Message> messages;
  final String myUid;
  final bool isGroup;
  final void Function(Message message) onDelete;

  const _MessageList({
    required this.messages,
    required this.myUid,
    required this.isGroup,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No messages yet. Say hello! 👋',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final older =
            index + 1 < messages.length ? messages[index + 1] : null;
        final startsDay = older == null ||
            !Formatters.isSameDay(message.createdAt, older.createdAt);
        return Column(
          key: ValueKey(message.id),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (startsDay)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    Formatters.dateSeparatorLabel(message.createdAt),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ),
            MessageBubble(
              message: message,
              isMine: message.senderId == myUid,
              isGroup: isGroup,
              onLongPress: () => onDelete(message),
            ),
          ],
        );
      },
    );
  }
}

/// Text input + photo button + mic/send. While recording, swaps to a
/// recording bar with elapsed time, cancel and send.
class _Composer extends StatelessWidget {
  final Conversation conversation;
  final TextEditingController textController;
  final bool isRecording;
  final Duration recordElapsed;
  final VoidCallback onSendText;
  final VoidCallback onAttachImage;
  final VoidCallback onStartRecording;
  final VoidCallback onCancelRecording;
  final VoidCallback onSendRecording;

  const _Composer({
    required this.conversation,
    required this.textController,
    required this.isRecording,
    required this.recordElapsed,
    required this.onSendText,
    required this.onAttachImage,
    required this.onStartRecording,
    required this.onCancelRecording,
    required this.onSendRecording,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (isRecording) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.delete_outline),
                color: theme.colorScheme.error,
                tooltip: 'Cancel recording',
                onPressed: onCancelRecording,
              ),
              const Icon(Icons.fiber_manual_record, color: Colors.red, size: 14),
              const SizedBox(width: 6),
              Text(
                Formatters.duration(recordElapsed),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(width: 8),
              const Expanded(child: Text('Recording…')),
              FilledButton.icon(
                onPressed: onSendRecording,
                icon: const Icon(Icons.send, size: 18),
                label: const Text('Send'),
              ),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              icon: const Icon(Icons.photo_outlined),
              tooltip: 'Send a photo',
              onPressed: onAttachImage,
            ),
            Expanded(
              child: TextField(
                controller: textController,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Write a chirkut…',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(24)),
                  ),
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                onSubmitted: (_) => onSendText(),
              ),
            ),
            const SizedBox(width: 4),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: textController,
              builder: (context, value, _) {
                final hasText = value.text.trim().isNotEmpty;
                return hasText
                    ? IconButton.filled(
                        icon: const Icon(Icons.send),
                        tooltip: 'Send',
                        onPressed: onSendText,
                      )
                    : IconButton.filled(
                        icon: const Icon(Icons.mic),
                        tooltip: 'Record a voice message',
                        onPressed: onStartRecording,
                      );
              },
            ),
          ],
        ),
      ),
    );
  }
}
