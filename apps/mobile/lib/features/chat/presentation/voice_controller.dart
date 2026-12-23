import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/core/state/session_controller.dart';
import 'package:study_coach/features/chat/data/voice_io.dart';
import 'package:study_coach/features/chat/domain/spoken_answer.dart';
import 'package:study_coach/features/chat/presentation/chat_controller.dart';

/// Where a spoken question is: the mic button and its label follow this.
enum VoicePhase { idle, recording, transcribing, thinking, speaking }

/// Why the last spoken question didn't get a spoken answer.
enum VoiceIssue { none, noPermission, notHeard, failed, limitReached }

class VoiceState {
  const new({
    this.phase = VoicePhase.idle,
    this.seconds = 0,
    this.issue = VoiceIssue.none,
  });

  final VoicePhase phase;

  /// Seconds recorded so far while [phase] is [VoicePhase.recording].
  final int seconds;
  final VoiceIssue issue;

  bool get isBusy =>
      phase == VoicePhase.transcribing || phase == VoicePhase.thinking;

  VoiceState copyWith({VoicePhase? phase, int? seconds, VoiceIssue? issue}) =>
      VoiceState(
        phase: phase ?? this.phase,
        seconds: seconds ?? this.seconds,
        issue: issue ?? this.issue,
      );
}

/// Talk with the coach: record a question, have the server transcribe it,
/// ask the coach like a typed message, and read the answer aloud.
class VoiceController extends Notifier<VoiceState> {
  /// Recording stops by itself here; the server takes up to two minutes.
  static const int maxSeconds = 60;

  /// Shorter clips are an accidental tap, not a question.
  static const int minBytes = 2000;

  Timer? _ticker;

  /// Bumped by [cancel] so a question still on its way is dropped.
  int _turn = 0;

  @override
  VoiceState build() {
    ref.onDispose(() => _ticker?.cancel());
    return const VoiceState();
  }

  QuestionRecorder get _recorder => ref.read(questionRecorderProvider);
  CoachSpeaker get _speaker => ref.read(coachSpeakerProvider);

  /// The mic button: starts recording, or sends what was recorded. While
  /// the coach is speaking it stops the voice and starts a new question.
  Future<void> toggle() async {
    switch (state.phase) {
      case VoicePhase.recording:
        await finish();
      case VoicePhase.speaking:
        await stopSpeaking();
        await start();
      case VoicePhase.idle:
        await start();
      case VoicePhase.transcribing:
      case VoicePhase.thinking:
        return;
    }
  }

  Future<void> start() async {
    if (!await _recorder.hasPermission()) {
      state = state.copyWith(issue: VoiceIssue.noPermission);
      return;
    }
    try {
      await _recorder.start();
    } on Object catch (error) {
      developer.log('recording failed to start: $error', name: 'voice');
      state = state.copyWith(issue: VoiceIssue.failed);
      return;
    }
    state = const VoiceState(phase: VoicePhase.recording);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final seconds = state.seconds + 1;
      state = state.copyWith(seconds: seconds);
      if (seconds >= maxSeconds) {
        unawaited(finish());
      }
    });
  }

  /// Stops recording, then transcribes, asks the coach and speaks.
  Future<void> finish() async {
    if (state.phase != VoicePhase.recording) {
      return;
    }
    _ticker?.cancel();
    final turn = ++_turn;
    state = state.copyWith(phase: VoicePhase.transcribing);
    try {
      final bytes = await _recorder.stop();
      if (bytes == null || bytes.length < minBytes) {
        _end(turn, VoiceIssue.notHeard);
        return;
      }
      final row = await ref
          .read(studyCoachApiProvider)
          .transcribeQuestion(
            courseId: ref.read(sessionProvider).focusCourseId,
            bytes: bytes,
            contentType: _recorder.contentType,
          );
      final text = (row['text'] as String? ?? '').trim();
      if (turn != _turn) {
        return;
      }
      if (text.isEmpty) {
        _end(turn, VoiceIssue.notHeard);
        return;
      }
      state = state.copyWith(phase: VoicePhase.thinking);
      final reply = await ref
          .read(chatControllerProvider.notifier)
          .askByVoice(text);
      final answer = reply?.answer?.trim() ?? '';
      if (turn != _turn || !ref.mounted) {
        return;
      }
      if (answer.isEmpty) {
        // The chat already shows that the coach couldn't be reached.
        _end(turn, VoiceIssue.none);
        return;
      }
      state = state.copyWith(phase: VoicePhase.speaking);
      await _speaker.speak(speakableText(answer), speechLanguageOf(answer));
      _end(turn, VoiceIssue.none);
    } on Object catch (error) {
      developer.log('voice question failed: $error', name: 'voice');
      _end(
        turn,
        UsageLimit.of(error) == null
            ? VoiceIssue.failed
            : VoiceIssue.limitReached,
      );
    }
  }

  Future<void> stopSpeaking() async {
    if (state.phase == VoicePhase.speaking) {
      _turn++;
      state = state.copyWith(phase: VoicePhase.idle);
      await _speaker.stop();
    }
  }

  /// Drops whatever is going on: a new chat, or the screen closing.
  Future<void> cancel() async {
    _turn++;
    _ticker?.cancel();
    final phase = state.phase;
    state = const VoiceState();
    if (phase == VoicePhase.recording) {
      await _recorder.cancel();
    } else if (phase == VoicePhase.speaking) {
      await _speaker.stop();
    }
  }

  /// The screen calls this once it has shown [VoiceState.issue].
  void clearIssue() => state = state.copyWith(issue: VoiceIssue.none);

  void _end(int turn, VoiceIssue issue) {
    if (turn == _turn && ref.mounted) {
      state = VoiceState(issue: issue);
    }
  }
}

final voiceControllerProvider = NotifierProvider<VoiceController, VoiceState>(
  VoiceController.new,
);
