import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parley/services/stt/stt_engine.dart';
import 'package:parley/services/stt/stt_recognizer.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart';

void main() {
  test('Moonshine uses the v2 ORT files', () {
    final OfflineModelConfig config = buildOfflineModelConfig(
      SttEngineKind.moonshine,
      Directory('/models'),
    );

    expect(config.moonshine.encoder, endsWith('encoder_model.ort'));
    expect(
      config.moonshine.mergedDecoder,
      endsWith('decoder_model_merged.ort'),
    );
    expect(config.tokens, endsWith('tokens.txt'));
    expect(config.whisper.encoder, isEmpty);
  });

  test('Whisper uses the int8 files with English transcription', () {
    final OfflineModelConfig config = buildOfflineModelConfig(
      SttEngineKind.whisper,
      Directory('/models'),
    );

    expect(config.modelType, 'whisper');
    expect(config.whisper.encoder, endsWith('tiny.en-encoder.int8.onnx'));
    expect(config.whisper.decoder, endsWith('tiny.en-decoder.int8.onnx'));
    expect(config.whisper.language, 'en');
    expect(config.whisper.task, 'transcribe');
    expect(config.tokens, endsWith('tiny.en-tokens.txt'));
    expect(config.moonshine.encoder, isEmpty);
  });

  test('DefaultSttRecognizerFactory creates a Sherpa recognizer', () async {
    final Directory directory = Directory('/models/whisper');

    final SttRecognizer recognizer = await DefaultSttRecognizerFactory().create(
      SttEngineKind.whisper,
      directory,
    );

    expect(recognizer, isA<SherpaSttRecognizer>());
    final SherpaSttRecognizer sherpa = recognizer as SherpaSttRecognizer;
    expect(sherpa.engine, SttEngineKind.whisper);
    expect(sherpa.modelDirectory.path, directory.path);
    await recognizer.dispose();
  });

  test('SherpaSttRecognizer refuses to transcribe before initialize', () async {
    final SherpaSttRecognizer recognizer = SherpaSttRecognizer(
      SttEngineKind.moonshine,
      Directory('/models/moonshine'),
    );

    await expectLater(recognizer.transcribe(Float32List(0)), throwsStateError);

    await recognizer.dispose();
    await recognizer.dispose();
  });
}
