import 'dart:async';
import 'dart:io';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/services/tenor_service.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../calls/domain/entities/call_session.dart';
import '../../../calls/presentation/providers/call_providers.dart';
import '../../../calls/presentation/screens/direct_call_screen.dart';
import '../../../users/domain/entities/user_profile.dart';
import '../../../users/presentation/providers/user_providers.dart';
import '../../domain/chat_helpers.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/repositories/chat_repository.dart';
import '../providers/chat_providers.dart';
import '../widgets/message_bubble.dart';

/// Reactions offered in the message action sheet.
const _reactionEmojis = ['❤️', '😂', '😮', '👍', '🙏', '😢'];

/// One conversation: realtime messages, text/photo/voice/emoji/GIF
/// composer, reply + reaction actions, call buttons, and mark-as-read
/// bookkeeping.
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

  /// The message currently being replied to, if any.
  Message? _replyTo;
  bool _showEmojiPanel = false;

  String get _myUid => ref.read(currentUidProvider) ?? '';

  /// Reply snapshot for the next outgoing message.
  ReplyInfo? get _replyInfo {
    final target = _replyTo;
    if (target == null) return null;
    return (
      replyToId: target.id,
      replyToSenderName: target.senderName,
      replyToPreview: replyPreview(target),
    );
  }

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
    final reply = _replyInfo;
    _textController.clear();
    setState(() => _replyTo = null);
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendText(
            conversation: conversation,
            senderId: _myUid,
            senderName: profile?.name ?? '',
            text: text,
            reply: reply,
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
    final reply = _replyInfo;
    setState(() {
      _sendingMedia = true;
      _replyTo = null;
    });
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendImage(
            conversation: conversation,
            senderId: _myUid,
            senderName: profile?.name ?? '',
            file: File(picked.path),
            reply: reply,
          );
    } catch (_) {
      _showError('Could not send the photo.');
    } finally {
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  Future<void> _sendGif(Conversation conversation) async {
    final picked = await showModalBottomSheet<GifResult>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const _GifPickerSheet(),
    );
    if (picked == null || !mounted) return;
    final profile = ref.read(currentProfileProvider).valueOrNull;
    final reply = _replyInfo;
    setState(() => _replyTo = null);
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendGif(
            conversation: conversation,
            senderId: _myUid,
            senderName: profile?.name ?? '',
            gifUrl: picked.url,
            reply: reply,
          );
    } catch (_) {
      _showError('Could not send the GIF.');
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

  Future<void> _finishRecording(
    Conversation conversation, {
    required bool send,
  }) async {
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
    final reply = _replyInfo;
    if (mounted) {
      setState(() {
        _sendingMedia = true;
        _replyTo = null;
      });
    }
    try {
      await ref
          .read(chatRepositoryProvider)
          .sendVoice(
            conversation: conversation,
            senderId: _myUid,
            senderName: profile?.name ?? '',
            file: File(path),
            durationMs: durationMs,
            reply: reply,
          );
    } catch (_) {
      _showError('Could not send the voice message.');
    } finally {
      if (mounted) setState(() => _sendingMedia = false);
    }
  }

  // ---------------------------------------------------------------------
  // Message actions (reply / react / delete)

  Future<void> _toggleReaction(Message message, String emoji) async {
    try {
      await ref
          .read(chatRepositoryProvider)
          .toggleReaction(widget.conversationId, message.id, _myUid, emoji);
    } catch (_) {
      _showError('Could not react to the message.');
    }
  }

  Future<void> _showMessageActions(Message message) async {
    final mine = message.senderId == _myUid;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final emoji in _reactionEmojis)
                    InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _toggleReaction(message, emoji);
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 28),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.reply),
              title: const Text('Reply'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                setState(() => _replyTo = message);
              },
            ),
            if (mine)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Delete'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _deleteMessage(message);
                },
              ),
          ],
        ),
      ),
    );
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

  void _toggleEmojiPanel() {
    setState(() => _showEmojiPanel = !_showEmojiPanel);
    if (_showEmojiPanel) {
      FocusScope.of(context).unfocus();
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
    final conversation = ref.watch(conversationProvider(widget.conversationId));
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
                    onMessageActions: _showMessageActions,
                    onToggleReaction: _toggleReaction,
                  ),
                ),
              ),
              _Composer(
                conversation: conv,
                textController: _textController,
                isRecording: _isRecording,
                recordElapsed: _recordElapsed,
                replyTo: _replyTo,
                emojiPanelOpen: _showEmojiPanel,
                onCancelReply: () => setState(() => _replyTo = null),
                onSendText: () => _sendText(conv),
                onAttachImage: () => _sendImage(conv),
                onOpenGif: () => _sendGif(conv),
                onToggleEmojiPanel: _toggleEmojiPanel,
                onTextFieldTap: () {
                  if (_showEmojiPanel) {
                    setState(() => _showEmojiPanel = false);
                  }
                },
                onStartRecording: _startRecording,
                onCancelRecording: () => _finishRecording(conv, send: false),
                onSendRecording: () => _finishRecording(conv, send: true),
              ),
              if (_showEmojiPanel && !_isRecording)
                EmojiPicker(
                  textEditingController: _textController,
                  config: const Config(
                    height: 280,
                    emojiViewConfig: EmojiViewConfig(columns: 8),
                  ),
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
            child: Icon(
              Icons.group,
              size: 18,
              color: theme.colorScheme.onPrimaryContainer,
            ),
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
  final void Function(Message message) onMessageActions;
  final void Function(Message message, String emoji) onToggleReaction;

  const _MessageList({
    required this.messages,
    required this.myUid,
    required this.isGroup,
    required this.onMessageActions,
    required this.onToggleReaction,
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
    final byId = <String, Message>{for (final m in messages) m.id: m};
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final older = index + 1 < messages.length ? messages[index + 1] : null;
        final startsDay =
            older == null ||
            !Formatters.isSameDay(message.createdAt, older.createdAt);
        final original = message.replyToId == null
            ? null
            : byId[message.replyToId];
        return Column(
          key: ValueKey(message.id),
          mainAxisSize: MainAxisSize.min,
          children: [
            if (startsDay)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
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
              myUid: myUid,
              replyOriginalDeleted: original?.isDeleted ?? false,
              onLongPress: () => onMessageActions(message),
              onToggleReaction: (emoji) => onToggleReaction(message, emoji),
            ),
          ],
        );
      },
    );
  }
}

/// Text input + emoji/photo/GIF buttons + mic/send, with an optional
/// reply preview bar on top. While recording, swaps to a recording bar
/// with elapsed time, cancel and send.
class _Composer extends StatelessWidget {
  final Conversation conversation;
  final TextEditingController textController;
  final bool isRecording;
  final Duration recordElapsed;
  final Message? replyTo;
  final bool emojiPanelOpen;
  final VoidCallback onCancelReply;
  final VoidCallback onSendText;
  final VoidCallback onAttachImage;
  final VoidCallback onOpenGif;
  final VoidCallback onToggleEmojiPanel;
  final VoidCallback onTextFieldTap;
  final VoidCallback onStartRecording;
  final VoidCallback onCancelRecording;
  final VoidCallback onSendRecording;

  const _Composer({
    required this.conversation,
    required this.textController,
    required this.isRecording,
    required this.recordElapsed,
    required this.replyTo,
    required this.emojiPanelOpen,
    required this.onCancelReply,
    required this.onSendText,
    required this.onAttachImage,
    required this.onOpenGif,
    required this.onToggleEmojiPanel,
    required this.onTextFieldTap,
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
              const Icon(
                Icons.fiber_manual_record,
                color: Colors.red,
                size: 14,
              ),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (replyTo != null)
            Container(
              margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
                border: Border(
                  left: BorderSide(color: theme.colorScheme.primary, width: 3),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.reply, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          replyTo!.senderName,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          replyPreview(replyTo!),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Cancel reply',
                    onPressed: onCancelReply,
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  icon: Icon(
                    emojiPanelOpen
                        ? Icons.keyboard_alt_outlined
                        : Icons.emoji_emotions_outlined,
                  ),
                  tooltip: 'Emoji',
                  onPressed: onToggleEmojiPanel,
                ),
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
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    onTap: onTextFieldTap,
                    onSubmitted: (_) => onSendText(),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.gif_box_outlined),
                  tooltip: 'Send a GIF',
                  onPressed: onOpenGif,
                ),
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
        ],
      ),
    );
  }
}

/// GIF search sheet (Tenor). Pops with the chosen [GifResult], or null.
/// Without a Tenor API key configured it shows a short note instead.
class _GifPickerSheet extends ConsumerStatefulWidget {
  const _GifPickerSheet();

  @override
  ConsumerState<_GifPickerSheet> createState() => _GifPickerSheetState();
}

class _GifPickerSheetState extends ConsumerState<_GifPickerSheet> {
  final _searchController = TextEditingController();
  Future<List<GifResult>>? _results;

  @override
  void initState() {
    super.initState();
    if (TenorService.isConfigured) {
      _results = ref.read(tenorServiceProvider).featured();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _search(String query) {
    setState(() {
      _results = query.trim().isEmpty
          ? ref.read(tenorServiceProvider).featured()
          : ref.read(tenorServiceProvider).search(query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.72,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Search GIFs (Tenor)',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: _search,
            ),
          ),
          Expanded(
            child: !TenorService.isConfigured
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'GIF search needs a free Tenor API key.\n'
                        'Add one in lib/core/config/gif_config.dart '
                        '(see the comment there) and restart the app.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : FutureBuilder<List<GifResult>>(
                    future: _results,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'Could not load GIFs. Check your connection '
                              'and try again.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        );
                      }
                      final gifs = snapshot.data ?? const [];
                      if (gifs.isEmpty) {
                        return const Center(child: Text('No GIFs found.'));
                      }
                      return GridView.builder(
                        padding: const EdgeInsets.all(8),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              crossAxisSpacing: 6,
                              mainAxisSpacing: 6,
                            ),
                        itemCount: gifs.length,
                        itemBuilder: (context, index) {
                          final gif = gifs[index];
                          return GestureDetector(
                            onTap: () => Navigator.of(context).pop(gif),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                gif.previewUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (context, _, _) => Container(
                                  color:
                                      theme.colorScheme.surfaceContainerHighest,
                                  child: const Icon(
                                    Icons.broken_image_outlined,
                                  ),
                                ),
                              ),
                            ),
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
