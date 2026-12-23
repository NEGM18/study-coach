import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/chat/data/voice_io.dart';
import 'package:study_coach/features/chat/domain/spoken_answer.dart';
import 'package:study_coach/features/chat/presentation/chat_controller.dart';
import 'package:study_coach/features/chat/presentation/voice_controller.dart';

class _MockApi extends Mock implements StudyCoachApi;

class _FakeRecorder implements QuestionRecorder {
  bool isAllowed = true;
  List<int>? bytes = List<int>.filled(8000, 1);
  bool isCancelled = false;

  @override
  String get contentType => 'audio/mp4';

  @override
  Future<bool> hasPermission() async => isAllowed;

  @override
  Future<void> start() async {}

  @override
  Future<List<int>?> stop() async => bytes;

  @override
  Future<void> cancel() async => isCancelled = true;

  @override
  Future<void> dispose() async {}
}

class _FakeSpeaker implements CoachSpeaker {
  final spoken = <(String, SpeechLanguage)>[];
  Completer<void>? playing;

  @override
  Future<void> speak(String text, SpeechLanguage language) {
    spoken.add((text, language));
    return (playing = Completer<void>()).future;
  }

  @override
  Future<void> stop() async => playing?.complete();
}

void main() {
  late _MockApi api;
  late _FakeRecorder recorder;
  late _FakeSpeaker speaker;
  late ProviderContainer container;

  setUp(() {
    api = _MockApi();
    recorder = _FakeRecorder();
    speaker = _FakeSpeaker();
    container = ProviderContainer(
      overrides: [
        studyCoachApiProvider.overrideWithValue(api),
        questionRecorderProvider.overrideWithValue(recorder),
        coachSpeakerProvider.overrideWithValue(speaker),
      ],
    );
    addTearDown(container.dispose);
    when(
      () => api.transcribeQuestion(
        courseId: any(named: 'courseId'),
        bytes: any(named: 'bytes'),
        contentType: any(named: 'contentType'),
      ),
    ).thenAnswer(
      (_) async => <String, Object?>{'text': 'يعني ايه overfitting؟'},
    );
    when(
      () => api.askCoach(
        courseId: any(named: 'courseId'),
        message: any(named: 'message'),
        history: any(named: 'history'),
      ),
    ).thenAnswer(
      (_) async => <String, Object?>{
        'answer': 'الـ overfitting إن الموديل حفظ الداتا.\n\n• مثال بسيط',
        'quotes': <Object?>[],
        'is_grounded': false,
      },
    );
  });

  VoiceController voice() => container.read(voiceControllerProvider.notifier);
  VoiceState state() => container.read(voiceControllerProvider);

  test('a spoken question is transcribed, asked and read aloud', () async {
    await voice().toggle();
    expect(state().phase, VoicePhase.recording);

    final done = voice().toggle();
    await pumpEventQueue();

    final messages = container.read(chatControllerProvider).messages;
    expect(messages.first.text, 'يعني ايه overfitting؟');
    expect(messages.first.isVoice, isTrue);
    expect(messages.last.answer, startsWith('الـ overfitting'));
    expect(state().phase, VoicePhase.speaking);
    expect(speaker.spoken.single.$2, SpeechLanguage.arabic);
    expect(speaker.spoken.single.$1, isNot(contains('•')));
    verify(
      () => api.askCoach(
        courseId: any(named: 'courseId'),
        message: 'يعني ايه overfitting؟',
        history: any(named: 'history'),
      ),
    ).called(1);

    speaker.playing!.complete();
    await done;
    expect(state().phase, VoicePhase.idle);
  });

  test('without mic permission nothing is recorded', () async {
    recorder.isAllowed = false;
    await voice().toggle();
    expect(state().phase, VoicePhase.idle);
    expect(state().issue, VoiceIssue.noPermission);
  });

  test('an empty transcript asks the user to try again', () async {
    when(
      () => api.transcribeQuestion(
        courseId: any(named: 'courseId'),
        bytes: any(named: 'bytes'),
        contentType: any(named: 'contentType'),
      ),
    ).thenAnswer((_) async => <String, Object?>{'text': '  '});
    await voice().toggle();
    await voice().toggle();
    expect(state().issue, VoiceIssue.notHeard);
    expect(container.read(chatControllerProvider).messages, isEmpty);
  });

  test('a too-short clip is not sent to the server', () async {
    recorder.bytes = <int>[1, 2, 3];
    await voice().toggle();
    await voice().toggle();
    expect(state().issue, VoiceIssue.notHeard);
    verifyNever(
      () => api.transcribeQuestion(
        courseId: any(named: 'courseId'),
        bytes: any(named: 'bytes'),
        contentType: any(named: 'contentType'),
      ),
    );
  });

  test('a failed upload reports a failure and stays idle', () async {
    when(
      () => api.transcribeQuestion(
        courseId: any(named: 'courseId'),
        bytes: any(named: 'bytes'),
        contentType: any(named: 'contentType'),
      ),
    ).thenThrow(Exception('offline'));
    await voice().toggle();
    await voice().toggle();
    expect(state().phase, VoicePhase.idle);
    expect(state().issue, VoiceIssue.failed);
  });

  test('cancel while recording throws the recording away', () async {
    await voice().toggle();
    await voice().cancel();
    expect(recorder.isCancelled, isTrue);
    expect(state().phase, VoicePhase.idle);
  });

  test('stop speaking ends the answer early', () async {
    await voice().toggle();
    final done = voice().toggle();
    await pumpEventQueue();
    expect(state().phase, VoicePhase.speaking);

    await voice().stopSpeaking();
    await done;
    expect(state().phase, VoicePhase.idle);
    expect(state().issue, VoiceIssue.none);
  });
}
