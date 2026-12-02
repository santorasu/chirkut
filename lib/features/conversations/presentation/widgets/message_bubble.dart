import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../domain/entities/message.dart';
import 'voice_player.dart';

/// One chat bubble: text, photo or voice clip, with time and (for 1-1
/// chats) delivery ticks on my own messages.
class MessageBubble extends StatelessWidget {
  final Message message;
  final bool isMine;
  final bool isGroup;

  /// Called on long-press of my own message (delete). Null disables it.
  final VoidCallback? onLongPress;

  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.isGroup,
    this.onLongPress,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bubbleColor =
        isMine ? scheme.primaryContainer : scheme.surfaceContainerHighest;
    final textColor =
        isMine ? scheme.onPrimaryContainer : scheme.onSurfaceVariant;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.75;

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
        MessageType.image => GestureDetector(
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
                      loadingBuilder: (context, child, progress) =>
                          progress == null
                              ? child
                              : const SizedBox(
                                  width: 220,
                                  height: 160,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                      errorBuilder: (context, _, _) => const SizedBox(
                        width: 200,
                        height: 150,
                        child: Center(
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
            ),
          ),
        MessageType.voice => VoicePlayer(
            key: ValueKey(message.mediaUrl ?? message.id),
            url: message.mediaUrl ?? '',
            durationMs: message.durationMs,
            foreground: textColor,
          ),
      };
    }

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: isMine && !message.isDeleted ? onLongPress : null,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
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
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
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
        ),
      ),
    );
  }
}
