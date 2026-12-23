import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:parley/features/settings/stt_models_controller.dart';
import 'package:parley/services/stt/stt_engine.dart';
import 'package:parley/services/stt/stt_model.dart';
import 'package:parley/services/stt/stt_model_manager.dart';
import 'package:parley/services/stt/stt_providers.dart';

class _MockSttModelManager extends Mock implements SttModelManager {}

void main() {
  late _MockSttModelManager manager;
  late StreamController<Map<SttEngineKind, SttModelStatus>> stateEvents;
  late Map<SttEngineKind, SttModelStatus> snapshot;
  late ProviderContainer container;

  setUp(() {
    manager = _MockSttModelManager();
    stateEvents =
        StreamController<Map<SttEngineKind, SttModelStatus>>.broadcast();
    snapshot = <SttEngineKind, SttModelStatus>{
      SttEngineKind.moonshine: const SttModelStatus(),
      SttEngineKind.whisper: const SttModelStatus(),
    };
    when(() => manager.states).thenAnswer((_) => stateEvents.stream);
    when(() => manager.snapshot).thenAnswer((_) => snapshot);
    when(() => manager.refresh()).thenAnswer((_) async {});
    when(
      () => manager.isReady(SttEngineKind.whisper),
    ).thenAnswer((_) async => false);
    when(
      () => manager.download(SttEngineKind.whisper),
    ).thenAnswer((_) async => true);
    when(
      () => manager.download(SttEngineKind.moonshine),
    ).thenAnswer((_) async => false);
    when(() => manager.cancel()).thenAnswer((_) async {});
    when(
      () => manager.delete(SttEngineKind.moonshine),
    ).thenAnswer((_) async {});
    when(
      () => manager.modelFor(SttEngineKind.whisper),
    ).thenReturn(sttModelFor(SttEngineKind.whisper));
    container = ProviderContainer(
      overrides: [sttModelManagerProvider.overrideWithValue(manager)],
    );
  });

  tearDown(() async {
    container.dispose();
    await pumpEventQueue();
    await stateEvents.close();
  });

  test('build returns the manager snapshot and starts a refresh', () async {
    final SttModelsState state = container.read(sttModelsControllerProvider);

    expect(
      state.statusOf(SttEngineKind.whisper).phase,
      SttModelPhase.notDownloaded,
    );
    expect(state.isBusy, isFalse);
    verify(() => manager.refresh()).called(1);
    await pumpEventQueue();
  });

  test('SttModelsState falls back to a default status and reports busy', () {
    const SttModelsState missing = SttModelsState(
      <SttEngineKind, SttModelStatus>{},
    );
    expect(
      missing.statusOf(SttEngineKind.whisper).phase,
      SttModelPhase.notDownloaded,
    );
    expect(missing.isBusy, isFalse);

    const SttModelsState busy = SttModelsState(<SttEngineKind, SttModelStatus>{
      SttEngineKind.whisper: SttModelStatus(
        phase: SttModelPhase.downloading,
        progress: 0.5,
      ),
    });
    expect(
      busy.statusOf(SttEngineKind.whisper).phase,
      SttModelPhase.downloading,
    );
    expect(busy.isBusy, isTrue);
  });

  test('manager state stream updates the controller state', () async {
    container.read(sttModelsControllerProvider);

    stateEvents.add(<SttEngineKind, SttModelStatus>{
      SttEngineKind.moonshine: const SttModelStatus(),
      SttEngineKind.whisper: const SttModelStatus(
        phase: SttModelPhase.downloading,
        progress: 0.25,
      ),
    });
    await pumpEventQueue();

    final SttModelsState state = container.read(sttModelsControllerProvider);
    expect(
      state.statusOf(SttEngineKind.whisper).phase,
      SttModelPhase.downloading,
    );
    expect(state.statusOf(SttEngineKind.whisper).progress, 0.25);
  });

  test('disposing the provider cancels the manager subscription', () async {
    container.read(sttModelsControllerProvider);
    await pumpEventQueue();
    expect(stateEvents.hasListener, isTrue);

    container.dispose();
    await pumpEventQueue();

    expect(stateEvents.hasListener, isFalse);
    container = ProviderContainer(); // Disposed again harmlessly in tearDown.
  });

  test('modelFor delegates to the manager', () async {
    final SttModelsController controller = container.read(
      sttModelsControllerProvider.notifier,
    );

    final SttModel? model = controller.modelFor(SttEngineKind.whisper);

    expect(model?.engine, SttEngineKind.whisper);
    verify(() => manager.modelFor(SttEngineKind.whisper)).called(1);
    await pumpEventQueue();
  });

  test('ensureRequired does not download a ready model', () async {
    when(
      () => manager.isReady(SttEngineKind.whisper),
    ).thenAnswer((_) async => true);

    await container.read(sttModelsControllerProvider.notifier).ensureRequired();

    verify(() => manager.refresh()).called(2);
    verifyNever(() => manager.download(SttEngineKind.whisper));
  });

  test('ensureRequired skips a model that is already busy', () async {
    snapshot = <SttEngineKind, SttModelStatus>{
      SttEngineKind.moonshine: const SttModelStatus(),
      SttEngineKind.whisper: const SttModelStatus(
        phase: SttModelPhase.downloading,
      ),
    };

    await container.read(sttModelsControllerProvider.notifier).ensureRequired();

    expect(container.read(sttModelsControllerProvider).isBusy, isTrue);
    verifyNever(() => manager.download(SttEngineKind.whisper));
  });

  test('ensureRequired downloads a missing Whisper model', () async {
    await container.read(sttModelsControllerProvider.notifier).ensureRequired();

    verify(() => manager.download(SttEngineKind.whisper)).called(1);
  });

  test('ensureRequired swallows download errors', () async {
    when(
      () => manager.download(SttEngineKind.whisper),
    ).thenAnswer((_) async => throw const SttModelException('network down'));

    await container.read(sttModelsControllerProvider.notifier).ensureRequired();

    verify(() => manager.download(SttEngineKind.whisper)).called(1);
  });

  test('download, cancel and delete delegate to the manager', () async {
    final SttModelsController controller = container.read(
      sttModelsControllerProvider.notifier,
    );

    expect(await controller.download(SttEngineKind.whisper), isTrue);
    expect(await controller.download(SttEngineKind.moonshine), isFalse);
    await controller.cancel();
    await controller.delete(SttEngineKind.moonshine);

    verify(() => manager.download(SttEngineKind.whisper)).called(1);
    verify(() => manager.download(SttEngineKind.moonshine)).called(1);
    verify(() => manager.cancel()).called(1);
    verify(() => manager.delete(SttEngineKind.moonshine)).called(1);
  });
}
