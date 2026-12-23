import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/chat.dart';

void main() {
  final DateTime createdAt = DateTime.utc(2026, 1, 1, 12);
  final DateTime updatedAt = DateTime.utc(2026, 1, 2, 12);

  group('ChatRole', () {
    test('fromValue maps stored values', () {
      expect(ChatRole.fromValue('user'), ChatRole.user);
      expect(ChatRole.fromValue('assistant'), ChatRole.assistant);
      expect(ChatRole.fromValue('event'), ChatRole.event);
      expect(ChatRole.user.value, 'user');
      expect(ChatRole.assistant.value, 'assistant');
      expect(ChatRole.event.value, 'event');
    });

    test('fromValue rejects unknown values', () {
      expect(() => ChatRole.fromValue('system'), throwsArgumentError);
      expect(() => ChatRole.fromValue(''), throwsArgumentError);
    });
  });

  group('Conversation', () {
    Conversation conversation() {
      return Conversation(
        id: 1,
        title: 'Chat',
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
    }

    test('copyWith replaces only the provided fields', () {
      final Conversation original = conversation();
      final Conversation same = original.copyWith();

      expect(identical(original, same), isFalse);
      expect(same, original);
      expect(same.hashCode, original.hashCode);

      final Conversation changed = original.copyWith(
        id: 2,
        title: 'Other',
        createdAt: DateTime.utc(2026, 1, 3),
        updatedAt: DateTime.utc(2026, 1, 4),
      );
      expect(changed.id, 2);
      expect(changed.title, 'Other');
      expect(changed.createdAt, DateTime.utc(2026, 1, 3));
      expect(changed.updatedAt, DateTime.utc(2026, 1, 4));
      expect(changed, isNot(original));
    });

    test('equality compares every field', () {
      final Conversation original = conversation();

      expect(original == original, isTrue);
      expect(original == original.copyWith(), isTrue);
      expect(original == Object(), isFalse);
      expect(original == original.copyWith(id: 2), isFalse);
      expect(original == original.copyWith(title: 'Other'), isFalse);
      expect(
        original == original.copyWith(createdAt: DateTime.utc(2026, 1, 3)),
        isFalse,
      );
      expect(
        original == original.copyWith(updatedAt: DateTime.utc(2026, 1, 4)),
        isFalse,
      );
    });

    test('toString identifies the conversation', () {
      expect(conversation().toString(), 'Conversation(id: 1, title: Chat)');
    });
  });

  group('ChatMessage', () {
    ChatMessage message() {
      return ChatMessage(
        id: 1,
        conversationId: 2,
        role: ChatRole.user,
        content: 'Hello',
        createdAt: createdAt,
        processedByNotes: false,
      );
    }

    test('copyWith replaces only the provided fields', () {
      final ChatMessage original = message();
      final ChatMessage same = original.copyWith();

      expect(identical(original, same), isFalse);
      expect(same, original);
      expect(same.hashCode, original.hashCode);

      final ChatMessage changed = original.copyWith(
        id: 9,
        conversationId: 10,
        role: ChatRole.assistant,
        content: 'Hi',
        createdAt: updatedAt,
        processedByNotes: true,
      );
      expect(changed.id, 9);
      expect(changed.conversationId, 10);
      expect(changed.role, ChatRole.assistant);
      expect(changed.content, 'Hi');
      expect(changed.createdAt, updatedAt);
      expect(changed.processedByNotes, isTrue);
      expect(changed, isNot(original));
    });

    test('equality compares every field', () {
      final ChatMessage original = message();

      expect(original == original, isTrue);
      expect(original == original.copyWith(), isTrue);
      expect(original == Object(), isFalse);
      expect(original == original.copyWith(id: 9), isFalse);
      expect(original == original.copyWith(conversationId: 10), isFalse);
      expect(original == original.copyWith(role: ChatRole.assistant), isFalse);
      expect(original == original.copyWith(content: 'Bye'), isFalse);
      expect(original == original.copyWith(createdAt: updatedAt), isFalse);
      expect(original == original.copyWith(processedByNotes: true), isFalse);
    });

    test('toString includes role and content', () {
      expect(
        message().toString(),
        'ChatMessage(id: 1, role: user, content: Hello)',
      );
    });
  });
}
