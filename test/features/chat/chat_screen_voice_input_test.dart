import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parley/features/chat/stt_mic_button.dart';
import 'package:parley/services/llm/llm_client.dart';
import 'package:parley/services/stt/stt_engine.dart';
import 'package:parley/services/stt/stt_service.dart';

import 'chat_screen_harness.dart';

void main() {
  setUp(setUpChatScreenHarness);
  tearDown(tearDownChatScreenHarness);

  group('ChatScreen voice input (22.1)', () {
    String inputText(WidgetTester tester) {
      return tester
          .widget<TextField>(find.byKey(const Key('chatInput')))
          .controller!
          .text;
    }

    testWidgets('mic inserts partial and final text', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await sttSettings.setEngine(SttEngineKind.moonshine);
      await pumpChatNoHook(tester);
      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();

      expect(tts.stopCalls, 1);
      expect(stt.calls, contains('start'));
      expect(find.byKey(const Key('chatListeningIndicator')), findsOneWidget);
      expect(find.byKey(const Key('chatSpectrum')), findsOneWidget);
      // Screen readers announce the recording state; the spectrum stays the
      // only visible indicator.
      expect(
        tester.getSemantics(find.byKey(const Key('chatListeningIndicator'))),
        matchesSemantics(label: 'Listening. Speak now.', isLiveRegion: true),
      );
      stt.emitSpectrum(<double>[0.2, 0.8, 0.4]);
      await tester.pump();

      stt.emitPartial('hello');
      await tester.pump();
      expect(inputText(tester), 'hello');

      stt.emitFinal('hello world');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(inputText(tester), 'hello world');
      expect(find.byKey(const Key('chatMicBusy')), findsOneWidget);
      expect(find.byKey(const Key('chatMicButton')), findsNothing);
      expect(find.byKey(const Key('chatListeningIndicator')), findsNothing);
      expect(find.byKey(const Key('chatProcessingIndicator')), findsOneWidget);

      stt.emitStopped();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.byKey(const Key('chatSendButton')), findsOneWidget);
      expect(find.byKey(const Key('chatMicButton')), findsNothing);
      expect(find.byKey(const Key('chatProcessingIndicator')), findsNothing);
      semantics.dispose();
    });

    testWidgets('mic stays hidden until the required model is ready', (
      WidgetTester tester,
    ) async {
      models.ready = false;
      await pumpChatNoHook(tester);

      expect(find.byKey(const Key('chatMicButton')), findsNothing);
      expect(find.byKey(const Key('chatSendButton')), findsNothing);
      expect(find.byKey(const Key('chatTrailingAction')), findsNothing);

      await tester.enterText(find.byKey(const Key('chatInput')), 'hello');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatSendButton')), findsOneWidget);
      expect(find.byKey(const Key('chatMicButton')), findsNothing);

      models.setReady(true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatMicButton')), findsNothing);

      await tester.enterText(find.byKey(const Key('chatInput')), '');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatMicButton')), findsOneWidget);
      expect(find.byKey(const Key('chatSendButton')), findsNothing);
    });

    testWidgets('send matches the mic footprint', (WidgetTester tester) async {
      await pumpChatNoHook(tester);
      final Size mic = tester.getSize(find.byKey(const Key('chatMicButton')));
      expect(mic, const Size(composerActionSize, composerActionSize));

      await tester.enterText(find.byKey(const Key('chatInput')), 'hello');
      await tester.pumpAndSettle();
      final Size send = tester.getSize(find.byKey(const Key('chatSendButton')));
      expect(send, mic);
    });

    testWidgets('typing swaps the mic for send and clearing swaps it back', (
      WidgetTester tester,
    ) async {
      await pumpChatNoHook(tester);
      expect(find.byKey(const Key('chatTrailingAction')), findsOneWidget);
      expect(find.byKey(const Key('chatMicButton')), findsOneWidget);
      expect(find.byKey(const Key('chatSendButton')), findsNothing);

      await tester.enterText(find.byKey(const Key('chatInput')), 'I said');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatTrailingAction')), findsOneWidget);
      expect(find.byKey(const Key('chatSendButton')), findsOneWidget);
      expect(find.byKey(const Key('chatMicButton')), findsNothing);

      await tester.enterText(find.byKey(const Key('chatInput')), '');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chatTrailingAction')), findsOneWidget);
      expect(find.byKey(const Key('chatMicButton')), findsOneWidget);
      expect(find.byKey(const Key('chatSendButton')), findsNothing);
    });

    testWidgets('shows processing while the engine is starting', (
      WidgetTester tester,
    ) async {
      stt.startEmitsStarted = false;
      await pumpChatNoHook(tester);

      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();
      expect(find.byKey(const Key('chatProcessingIndicator')), findsOneWidget);

      stt.emitStarted();
      await tester.pump();
      expect(find.byTooltip('Stop voice input'), findsOneWidget);
      expect(find.byKey(const Key('chatProcessingIndicator')), findsNothing);
    });

    testWidgets('mic button grows with the input level', (
      WidgetTester tester,
    ) async {
      double scale() => tester
          .widget<Transform>(find.byKey(const Key('chatMicScale')))
          .transform
          .getMaxScaleOnAxis();

      await pumpChatNoHook(tester);
      expect(scale(), 1);

      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();
      stt.emitLevel(0.9);
      await tester.pump();
      expect(scale(), greaterThan(1.2));

      stt.emitStopped();
      await tester.pump();
      expect(scale(), 1);
    });

    testWidgets('mic size follows intermediate levels', (
      WidgetTester tester,
    ) async {
      double scale() => tester
          .widget<Transform>(find.byKey(const Key('chatMicScale')))
          .transform
          .getMaxScaleOnAxis();

      await pumpChatNoHook(tester);
      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();

      stt.emitLevel(0.25);
      await tester.pump();
      final double soft = scale();

      stt.emitLevel(0.8);
      await tester.pump();
      final double loud = scale();

      expect(soft, greaterThan(1.05));
      expect(loud, greaterThan(soft + 0.1));
    });

    testWidgets('mic keeps a soft pulse while listening', (
      WidgetTester tester,
    ) async {
      double scale() => tester
          .widget<Transform>(find.byKey(const Key('chatMicScale')))
          .transform
          .getMaxScaleOnAxis();

      await pumpChatNoHook(tester);
      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();
      stt.emitLevel(0.5);
      await tester.pump();

      final List<double> samples = <double>[];
      for (int i = 0; i < 8; i++) {
        samples.add(scale());
        await tester.pump(const Duration(milliseconds: 100));
      }
      final double low = samples.reduce((double a, double b) => a < b ? a : b);
      final double high = samples.reduce((double a, double b) => a > b ? a : b);
      expect(high - low, greaterThan(0.015));
    });

    testWidgets('auto-send sends the final text once', (
      WidgetTester tester,
    ) async {
      await sttSettings.setAutoSend(true);
      llm.streamHandler = (_) =>
          Stream.fromIterable([const TextDelta('reply'), const StreamDone()]);
      await pumpChatNoHook(tester);

      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();
      stt.emitFinal('hello there');
      await tester.pumpAndSettle();

      expect(find.text('hello there'), findsWidgets);
      expect(inputText(tester), isEmpty);
      expect(llm.streamCalls, hasLength(1));
    });

    testWidgets('a recognition failure shows a clear message', (
      WidgetTester tester,
    ) async {
      await pumpChatNoHook(tester);
      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();

      stt.emitFailure(const SttUnavailableFailure());
      await tester.pumpAndSettle();

      expect(
        find.text(const SttUnavailableFailure().userMessage),
        findsOneWidget,
      );
      expect(find.byKey(const Key('chatMicButton')), findsOneWidget);
    });

    testWidgets('tapping the mic again stops listening', (
      WidgetTester tester,
    ) async {
      await pumpChatNoHook(tester);
      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();

      await tester.tap(find.byKey(const Key('chatMicButton')));
      await tester.pump();

      expect(stt.calls, contains('stop'));
      expect(find.byKey(const Key('chatMicBusy')), findsOneWidget);
    });
  });
}
