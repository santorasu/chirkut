import 'package:chirkut/features/calls/domain/entities/call_room.dart';
import 'package:chirkut/features/calls/domain/entities/call_session.dart';
import 'package:chirkut/features/conversations/domain/entities/conversation.dart';
import 'package:chirkut/features/conversations/domain/entities/message.dart';
import 'package:chirkut/features/users/domain/entities/user_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserProfile', () {
    test('round-trips through its Firestore map', () {
      final profile = UserProfile(
        uid: 'uid-1',
        name: 'Santo Rahman',
        email: 'santo@example.com',
        photoUrl: 'https://example.com/p.jpg',
        isOnline: true,
        lastSeen: DateTime(2026, 12, 1, 18, 30),
        createdAt: DateTime(2026, 11, 20, 9, 0),
      );

      final restored = UserProfile.fromMap('uid-1', profile.toMap());

      expect(restored, profile);
      expect(restored.toMap()['nameLower'], 'santo rahman');
      expect(restored.toMap()['emailLower'], 'santo@example.com');
    });

    test('missing optional fields fall back sensibly', () {
      final restored = UserProfile.fromMap('uid-2', <String, dynamic>{
        'name': 'Imran',
        'email': 'imran@example.com',
      });
      expect(restored.photoUrl, isNull);
      expect(restored.isOnline, isFalse);
      expect(restored.lastSeen, isNull);
    });
  });

  group('Conversation', () {
    test('group conversation round-trips, including unread counts', () {
      final conversation = Conversation(
        id: 'conv-1',
        type: ConversationType.group,
        name: 'Family',
        memberIds: const ['a', 'b', 'c'],
        lastMessage: 'hello',
        lastMessageType: 'text',
        lastSenderId: 'a',
        lastMessageAt: DateTime(2026, 12, 1, 12, 0),
        unreadCounts: const {'a': 0, 'b': 2, 'c': 5},
        createdBy: 'a',
        createdAt: DateTime(2026, 11, 30, 8, 0),
      );

      final restored = Conversation.fromMap('conv-1', conversation.toMap());

      expect(restored, conversation);
      expect(restored.isGroup, isTrue);
      expect(restored.memberIds, ['a', 'b', 'c']);
      expect(restored.unreadCounts, {'a': 0, 'b': 2, 'c': 5});
      expect(restored.unreadFor('b'), 2);
      expect(restored.unreadFor('nobody'), 0);
      expect(restored.otherMemberId('a'), isNull); // groups have no "other"
    });

    test('direct conversation finds the other member', () {
      final conversation = Conversation(
        id: 'direct_a_b',
        type: ConversationType.direct,
        memberIds: const ['a', 'b'],
        createdBy: 'a',
        createdAt: DateTime(2026, 12, 1),
      );
      expect(conversation.isGroup, isFalse);
      expect(conversation.otherMemberId('a'), 'b');
      expect(conversation.otherMemberId('b'), 'a');
    });
  });

  group('Message', () {
    test('text message round-trips', () {
      final message = Message(
        id: 'm1',
        senderId: 'a',
        senderName: 'Santo',
        type: MessageType.text,
        text: 'hello there',
        status: MessageStatus.delivered,
        readBy: const ['b'],
        createdAt: DateTime(2026, 12, 1, 10, 15),
      );

      final restored = Message.fromMap('m1', message.toMap());

      expect(restored, message);
      expect(restored.readBy, ['b']);
    });

    test('voice message keeps duration and media url', () {
      final message = Message(
        id: 'm2',
        senderId: 'b',
        senderName: 'Imran',
        type: MessageType.voice,
        mediaUrl: 'https://example.com/v.m4a',
        durationMs: 7300,
        createdAt: DateTime(2026, 12, 1, 11, 0),
      );

      final restored = Message.fromMap('m2', message.toMap());

      expect(restored.type, MessageType.voice);
      expect(restored.mediaUrl, 'https://example.com/v.m4a');
      expect(restored.durationMs, 7300);
      expect(restored.status, MessageStatus.sent);
      expect(restored.isDeleted, isFalse);
    });

    test('unknown type/status values fall back to text/sent', () {
      final restored = Message.fromMap('m3', <String, dynamic>{
        'senderId': 'a',
        'type': 'something-else',
        'status': 'weird',
      });
      expect(restored.type, MessageType.text);
      expect(restored.status, MessageStatus.sent);
    });

    test('reply fields round-trip', () {
      final message = Message(
        id: 'm4',
        senderId: 'b',
        senderName: 'Imran',
        type: MessageType.text,
        text: 'yes, exactly!',
        replyToId: 'm1',
        replyToSenderName: 'Santo',
        replyToPreview: 'hello there',
        createdAt: DateTime(2026, 12, 1, 10, 20),
      );

      final restored = Message.fromMap('m4', message.toMap());

      expect(restored, message);
      expect(restored.isReply, isTrue);
      expect(restored.replyToId, 'm1');
      expect(restored.replyToSenderName, 'Santo');
      expect(restored.replyToPreview, 'hello there');
    });

    test('reactions round-trip', () {
      final message = Message(
        id: 'm5',
        senderId: 'a',
        senderName: 'Santo',
        type: MessageType.text,
        text: 'big news',
        reactions: const {'b': '❤️', 'c': '😂'},
        createdAt: DateTime(2026, 12, 1, 10, 25),
      );

      final restored = Message.fromMap('m5', message.toMap());

      expect(restored.reactions, {'b': '❤️', 'c': '😂'});
      expect(restored.toMap()['reactions'], {'b': '❤️', 'c': '😂'});
    });

    test('gif message round-trips', () {
      final message = Message(
        id: 'm6',
        senderId: 'a',
        senderName: 'Santo',
        type: MessageType.gif,
        mediaUrl: 'https://media.tenor.com/example.gif',
        createdAt: DateTime(2026, 12, 1, 10, 30),
      );

      final restored = Message.fromMap('m6', message.toMap());

      expect(restored, message);
      expect(restored.type, MessageType.gif);
      expect(restored.mediaUrl, 'https://media.tenor.com/example.gif');
    });

    test('old documents without reply/reaction fields still parse', () {
      final restored = Message.fromMap('m7', <String, dynamic>{
        'senderId': 'a',
        'senderName': 'Santo',
        'type': 'text',
        'text': 'from an older app version',
      });
      expect(restored.isReply, isFalse);
      expect(restored.replyToId, isNull);
      expect(restored.replyToSenderName, isNull);
      expect(restored.replyToPreview, isNull);
      expect(restored.reactions, isEmpty);
    });
  });

  group('CallSession', () {
    test('round-trips with offer and answer', () {
      final session = CallSession(
        id: 'call-1',
        callerId: 'a',
        callerName: 'Santo',
        calleeId: 'b',
        calleeName: 'Imran',
        conversationId: 'direct_a_b',
        kind: CallKind.video,
        status: CallStatus.ongoing,
        offer: const {'type': 'offer', 'sdp': 'sdp-offer'},
        answer: const {'type': 'answer', 'sdp': 'sdp-answer'},
        createdAt: DateTime(2026, 12, 1, 20, 0),
      );

      final restored = CallSession.fromMap('call-1', session.toMap());

      expect(restored, session);
      expect(restored.isVideo, isTrue);
      expect(restored.offer, {'type': 'offer', 'sdp': 'sdp-offer'});
      expect(restored.answer, {'type': 'answer', 'sdp': 'sdp-answer'});
    });
  });

  group('CallRoom', () {
    test('round-trips participants and status', () {
      final room = CallRoom(
        conversationId: 'conv-9',
        hostId: 'a',
        participantIds: const ['a', 'b', 'c'],
        createdAt: DateTime(2026, 12, 1, 21, 0),
      );

      final restored = CallRoom.fromMap('conv-9', room.toMap());

      expect(restored, room);
      expect(restored.isActive, isTrue);
      expect(restored.participantIds, ['a', 'b', 'c']);
    });

    test('an ended room reads back inactive', () {
      final restored = CallRoom.fromMap('conv-9', <String, dynamic>{
        'hostId': 'a',
        'status': 'ended',
        'participants': <String>[],
      });
      expect(restored.isActive, isFalse);
    });
  });
}
