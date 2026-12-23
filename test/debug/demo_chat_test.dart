import 'package:flutter_test/flutter_test.dart';
import 'package:parley/data/models/chat.dart';
import 'package:parley/debug/demo_chat.dart';
import 'package:parley/services/llm/llm_client.dart';

import '../helpers/fake_chat_repository.dart';
import '../helpers/fake_clock.dart';

class _FakeLlmClient implements LlmClient {
  @override
  Future<String> complete(
    List<LlmMessage> messages, {
    double temperature = 0.2,
  }) async {
    return '{}';
  }

  @override
  Stream<LlmEvent> streamChat(
    List<LlmMessage> messages, {
    List<Map<String, dynamic>>? tools,
    double temperature = 0.8,
  }) {
    return const Stream<LlmEvent>.empty();
  }
}

class _ThrowingChatRepository extends FakeChatRepository {
  _ThrowingChatRepository({required super.clock});

  @override
  Future<Conversation?> getConversation(int id) async {
    throw StateError('database unavailable');
  }
}

Future<String> _collectReply(
  DemoLlmClient client,
  List<LlmMessage> messages,
) async {
  final StringBuffer buffer = StringBuffer();
  bool done = false;
  await for (final LlmEvent event in client.streamChat(messages)) {
    if (event is TextDelta) {
      buffer.write(event.text);
    } else if (event is StreamDone) {
      done = true;
    }
  }
  expect(done, isTrue);
  return buffer.toString();
}

void main() {
  late FakeClock clock;

  setUp(() {
    clock = FakeClock(DateTime.utc(2026, 1, 10, 12));
  });

  group('ensureDemoChat', () {
    test('creates and seeds a demo conversation once', () async {
      final FakeChatRepository chats = FakeChatRepository(clock: clock);

      final int id = await ensureDemoChat(chats);

      final Conversation? conversation = await chats.getConversation(id);
      expect(conversation?.title, demoChatTitle);
      final List<ChatMessage> messages = await chats.listMessages(id);
      expect(messages, hasLength(8));
      expect(messages.first.role, ChatRole.user);
      expect(messages.first.content, demoChatTitle);
      expect(messages[1].role, ChatRole.assistant);
      expect(messages.last.role, ChatRole.assistant);
      expect((await chats.listConversations()).single.id, id);

      final int again = await ensureDemoChat(chats);

      expect(again, id);
      expect(await chats.listConversations(), hasLength(1));
      expect(await chats.listMessages(id), hasLength(8));
    });

    test('seeds an existing empty demo conversation', () async {
      final FakeChatRepository chats = FakeChatRepository(clock: clock);
      final Conversation empty = await chats.createConversation(
        title: demoChatTitle,
      );
      expect(await chats.listMessages(empty.id), isEmpty);

      final int id = await ensureDemoChat(chats);

      expect(id, empty.id);
      expect(await chats.listConversations(), hasLength(1));
      expect(await chats.listMessages(empty.id), hasLength(8));
    });
  });

  group('resolveChatLlmClient', () {
    test('uses the demo client only for the demo conversation', () async {
      final FakeChatRepository chats = FakeChatRepository(clock: clock);
      final int demoId = await ensureDemoChat(chats);
      final Conversation regular = await chats.createConversation(
        title: 'Regular chat',
      );
      final _FakeLlmClient real = _FakeLlmClient();

      expect(
        await resolveChatLlmClient(
          chats: chats,
          conversationId: demoId,
          real: real,
        ),
        same(demoLlmClient),
      );
      expect(
        await resolveChatLlmClient(
          chats: chats,
          conversationId: regular.id,
          real: real,
        ),
        same(real),
      );
      expect(
        await resolveChatLlmClient(
          chats: chats,
          conversationId: 999,
          real: real,
        ),
        same(real),
      );
    });

    test('falls back to the real client when the lookup fails', () async {
      final _ThrowingChatRepository chats = _ThrowingChatRepository(
        clock: clock,
      );
      final _FakeLlmClient real = _FakeLlmClient();

      final LlmClient client = await resolveChatLlmClient(
        chats: chats,
        conversationId: 1,
        real: real,
      );

      expect(client, same(real));
    });
  });

  group('DemoLlmClient', () {
    test('complete returns an empty JSON object', () async {
      final DemoLlmClient client = DemoLlmClient();

      expect(
        await client.complete(const <LlmMessage>[
          LlmMessage(role: LlmRole.user, content: 'Hello'),
        ]),
        '{}',
      );
    });

    test('streamChat cycles through three canned replies', () async {
      final DemoLlmClient client = DemoLlmClient();

      final String first = await _collectReply(client, const <LlmMessage>[]);
      expect(first, contains('This is a local demo reply.'));
      expect(first, contains('You said: "Hello"'));

      final String second = await _collectReply(client, const <LlmMessage>[
        LlmMessage(role: LlmRole.user, content: 'I like tea'),
      ]);
      expect(second, contains('Good practice!'));
      expect(second, contains('I like tea'));

      final String third = await _collectReply(client, const <LlmMessage>[
        LlmMessage(role: LlmRole.user, content: 'Again'),
      ]);
      expect(third, contains('Demo reply #3.'));
      expect(third, contains('keep answering locally'));

      final String fourth = await _collectReply(client, const <LlmMessage>[
        LlmMessage(role: LlmRole.user, content: 'Loop'),
      ]);
      expect(fourth, contains('This is a local demo reply.'));
      expect(fourth, contains('You said: "Loop"'));
    });
  });
}
