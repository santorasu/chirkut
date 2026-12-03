import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/message.dart';
import 'voice_player.dart';

/// One chat bubble: text, photo, GIF or voice clip, an optional quoted
/// reply block, reaction chips, and time (plus delivery ticks on my own
/// messages in 1-1 chats).
class MessageBubble extends StatelessWidget {
  final Message message;
  final bool isMine;
  final bool isGroup;

  /// The signed-in user's uid (highlights their own reaction chips).
  final String myUid;

  /// True when this message quotes a reply whose original has since
  /// been deleted — the quote then reads "Original message deleted".
  final bool replyOriginalDeleted;

  /// Called on long-press of any non-deleted message (reply / react /
  /// delete menu). Null disables it.
  final VoidCallback? onLongPress;

  /// Called when a reaction chip is tapped (toggles my reaction).
  final void Function(String emoji)? onToggleReaction;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.isGroup,
    this.myUid = '',
    this.replyOriginalDeleted = false,
    this.onLongPress,
    this.onToggleReaction,
  });

  Widget _ticks(BuildContext context) {
    final (icon, color) = switch (message.status) {
      MessageStatus.sent => (Icons.check, Colors.grey),
      MessageStatus.delivered => (Icons.done_all, Colors.grey),
      MessageStatus.read => (Icons.done_all, Colors.blue),
    };
    return Icon(icon, size: 15, color: color);
  }

  void _showFullImage(BuildContext context) {
    final url = message.mediaUrl;
    if (url == null) return;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(child: Image.network(url, fit: BoxFit.contain)),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imageContent(BuildContext context) {
    return GestureDetector(
      onTap: () => _showFullImage(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: message.mediaUrl == null
            ? const SizedBox(
                width: 200,
                height: 150,
                child: Center(child: Icon(Icons.broken_image_outlined)),
              )
            : Image.network(
                message.mediaUrl!,
                width: 220,
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        width: 220,
                        height: 160,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                errorBuilder: (context, _, _) => const SizedBox(
                  width: 200,
                  height: 150,
                  child: Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
      ),
    );
  }

  Widget _replyQuote(BuildContext context, Color textColor) {
    final theme = Theme.of(context);
    final preview = replyOriginalDeleted
        ? 'Original message deleted'
        : (message.replyToPreview ?? '');
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: textColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message.replyToSenderName ?? '',
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            preview,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: textColor.withValues(alpha: 0.75),
              fontStyle: replyOriginalDeleted
                  ? FontStyle.italic
                  : FontStyle.normal,
            ),
          ),
        ],
      ),
    );
  }

  /// Reaction chips grouped by emoji, most-used first.
  Widget _reactionChips(BuildContext context) {
    final counts = <String, int>{};
    for (final emoji in message.reactions.values) {
      counts[emoji] = (counts[emoji] ?? 0) + 1;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final entry in entries)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: GestureDetector(
              onTap: () => onToggleReaction?.call(entry.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: message.reactions[myUid] == entry.key
                      ? theme.colorScheme.primaryContainer
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  entry.value > 1 ? '${entry.key} ${entry.value}' : entry.key,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bubbleColor = isMine
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final textColor = isMine
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.75;
    final hasReactions = message.reactions.isNotEmpty && !message.isDeleted;

    Widget content;
    if (message.isDeleted) {
      content = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block, size: 15, color: textColor.withValues(alpha: 0.7)),
          const SizedBox(width: 6),
          Text(
            'This message was deleted',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontStyle: FontStyle.italic,
              color: textColor.withValues(alpha: 0.7),
            ),
          ),
        ],
      );
    } else {
      content = switch (message.type) {
        MessageType.text => Text(
          message.text,
          style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
        ),
        MessageType.image => _imageContent(context),
        MessageType.gif => _imageContent(context),
        MessageType.voice => VoicePlayer(
          key: ValueKey(message.mediaUrl ?? message.id),
          url: message.mediaUrl ?? '',
          durationMs: message.durationMs,
          foreground: textColor,
        ),
      };
    }

    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: bubbleColor,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(isMine ? 16 : 4),
          bottomRight: Radius.circular(isMine ? 4 : 16),
        ),
      ),
      child: Column(
        crossAxisAlignment: isMine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isGroup && !isMine && !message.isDeleted)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                message.senderName,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (message.isReply && !message.isDeleted)
            _replyQuote(context, textColor),
          content,
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                Formatters.messageTime(message.createdAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: textColor.withValues(alpha: 0.65),
                ),
              ),
              if (isMine && !isGroup) ...[
                const SizedBox(width: 4),
                _ticks(context),
              ],
            ],
          ),
        ],
      ),
    );

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: message.isDeleted ? null : onLongPress,
        child: Container(
          margin: EdgeInsets.fromLTRB(12, 3, 12, hasReactions ? 13 : 3),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              bubble,
              if (hasReactions)
                Positioned(
                  bottom: -11,
                  left: isMine ? null : 8,
                  right: isMine ? 8 : null,
                  child: _reactionChips(context),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
