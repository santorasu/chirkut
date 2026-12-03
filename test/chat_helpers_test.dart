import 'package:chirkut/features/conversations/domain/chat_helpers.dart';
import 'package:chirkut/features/conversations/domain/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('directConversationId', () {
    test('is the same from both sides', () {
      expect(
        directConversationId('user-a', 'user-b'),
        directConversationId('user-b', 'user-a'),
      );
    });

    test('sorts the uids and prefixes the id', () {
      expect(directConversationId('zzz', 'aaa'), 'direct_aaa_zzz');
    });

    test('different pairs give different ids', () {
      expect(
        directConversationId('a', 'b'),
        isNot(directConversationId('a', 'c')),
      );
    });
  });

  group('unread math', () {
    test('sending bumps everyone except the sender', () {
      final next = unreadAfterSend(
        const {'a': 3, 'b': 1, 'c': 0},
        const ['a', 'b', 'c'],
        'a',
      );
      expect(next, {'a': 0, 'b': 2, 'c': 1});
    });

    test('sending into an empty map starts everyone else at 1', () {
      final next = unreadAfterSend(const {}, const ['a', 'b'], 'b');
      expect(next, {'a': 1, 'b': 0});
    });

    test('reading resets only my own count', () {
      final next = unreadAfterRead(const {'a': 4, 'b': 2}, 'a');
      expect(next, {'a': 0, 'b': 2});
    });

    test('reading when absent from the map is a no-op', () {
      const current = {'b': 2};
      expect(unreadAfterRead(current, 'a'), current);
    });
  });

  group('messagePreview', () {
    Message message({
      MessageType type = MessageType.text,
      String text = '',
      bool isDeleted = false,
    }) {
      return Message(
        id: 'm',
        senderId: 'a',
        senderName: 'A',
        type: type,
        text: text,
        isDeleted: isDeleted,
        createdAt: DateTime(2026, 12, 1),
      );
    }

    test('text passes through, long text is truncated', () {
      expect(messagePreview(message(text: 'hi')), 'hi');
      final long = messagePreview(message(text: 'x' * 120));
      expect(long.length, 81); // 80 chars + ellipsis
      expect(long.endsWith('…'), isTrue);
    });

    test('media messages get fixed labels', () {
      expect(messagePreview(message(type: MessageType.image)), '📷 Photo');
      expect(
        messagePreview(message(type: MessageType.voice)),
        '🎤 Voice message',
      );
      expect(messagePreview(message(type: MessageType.gif)), '🎞️ GIF');
    });

    test('deleted wins over everything', () {
      expect(
        messagePreview(message(text: 'secret', isDeleted: true)),
        'This message was deleted',
      );
    });
  });

  group('replyPreview', () {
    Message message({
      MessageType type = MessageType.text,
      String text = '',
      bool isDeleted = false,
    }) {
      return Message(
        id: 'm',
        senderId: 'a',
        senderName: 'A',
        type: type,
        text: text,
        isDeleted: isDeleted,
        createdAt: DateTime(2026, 12, 1),
      );
    }

    test('text passes through, long text is truncated at 60', () {
      expect(replyPreview(message(text: 'short')), 'short');
      final long = replyPreview(message(text: 'y' * 100));
      expect(long.length, 61); // 60 chars + ellipsis
    });

    test('media messages get plain labels', () {
      expect(replyPreview(message(type: MessageType.image)), 'Photo');
      expect(replyPreview(message(type: MessageType.voice)), 'Voice message');
      expect(replyPreview(message(type: MessageType.gif)), 'GIF');
    });

    test('deleted originals read as deleted', () {
      expect(
        replyPreview(message(text: 'gone', isDeleted: true)),
        'This message was deleted',
      );
    });
  });
}
