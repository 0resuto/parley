import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:parley/services/stt/stt_recorder.dart';
import 'package:record/record.dart';

class _MockAudioRecorder extends Mock implements AudioRecorder {}

void main() {
  setUpAll(() {
    registerFallbackValue(const RecordConfig());
  });

  late _MockAudioRecorder recorder;
  late StreamController<Uint8List> source;
  late RecordSttRecorder stt;

  setUp(() {
    recorder = _MockAudioRecorder();
    source = StreamController<Uint8List>();
    stt = RecordSttRecorder(recorder);
    when(() => recorder.hasPermission()).thenAnswer((_) async => true);
    when(
      () => recorder.startStream(any()),
    ).thenAnswer((_) async => source.stream);
    when(() => recorder.stop()).thenAnswer((_) async => null);
    when(() => recorder.cancel()).thenAnswer((_) async {});
    when(() => recorder.dispose()).thenAnswer((_) async {});
  });

  tearDown(() async {
    if (!source.isClosed) {
      unawaited(source.close());
    }
  });

  test('hasPermission delegates to the recorder', () async {
    expect(await stt.hasPermission(), isTrue);
    verify(() => recorder.hasPermission()).called(1);
  });

  test('start forwards the PCM16 config and chunks/errors', () async {
    final List<Uint8List> chunks = [];
    final List<Object> errors = [];
    final StreamSubscription<Uint8List> subscription = stt.chunks.listen(
      chunks.add,
      onError: errors.add,
    );

    await stt.start();

    final RecordConfig config =
        verify(() => recorder.startStream(captureAny())).captured.single
            as RecordConfig;
    expect(config.encoder, AudioEncoder.pcm16bits);
    expect(config.sampleRate, 16000);
    expect(config.numChannels, 1);
    expect(config.autoGain, isFalse);
    expect(config.echoCancel, isFalse);
    expect(config.noiseSuppress, isFalse);
    expect(config.streamBufferSize, 1024);

    source.add(Uint8List.fromList(<int>[1, 2, 3]));
    source.addError(StateError('microphone failed'));
    await pumpEventQueue();

    expect(chunks, hasLength(1));
    expect(chunks.single, <int>[1, 2, 3]);
    expect(errors, hasLength(1));
    expect(errors.single, isA<StateError>());

    await subscription.cancel();
    await source.close();
    await stt.dispose();
    verify(() => recorder.dispose()).called(1);
  });

  test(
    'stop waits for the source to close and releases the subscription',
    () async {
      await stt.start();
      bool stopped = false;
      final Future<void> stopFuture = stt.stop().then((_) {
        stopped = true;
      });

      await pumpEventQueue();
      verify(() => recorder.stop()).called(1);
      expect(stopped, isFalse);
      expect(source.hasListener, isTrue);

      await source.close();
      await stopFuture;

      expect(stopped, isTrue);
      expect(source.hasListener, isFalse);

      await stt.dispose();
      verify(() => recorder.dispose()).called(1);
    },
  );

  test('stop times out when the source never closes', () async {
    await stt.start();

    await stt.stop();

    expect(source.hasListener, isFalse);
    await stt.dispose();
  });

  test('cancel swallows recorder errors and dispose cleans up', () async {
    await stt.start();
    when(
      () => recorder.cancel(),
    ).thenAnswer((_) async => throw StateError('recorder not running'));

    await stt.cancel();

    expect(source.hasListener, isFalse);
    await stt.dispose();
    verify(() => recorder.dispose()).called(1);
  });
}
