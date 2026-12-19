import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:just_audio/just_audio.dart';
import 'package:study_coach/core/network/study_coach_api.dart';

/// Plays a recorded lecture's own audio file, streamed from a private,
/// expiring link the API hands out (`GET /lectures/{id}/audio`).
///
/// The link is fetched on the first play, so opening the Content tab costs
/// nothing until the student presses play or taps a transcript line.
class LecturePlayer {
  new({required this.lectureId, required this.api});

  /// Playback speeds the speed pill cycles through.
  static const List<double> speeds = <double>[1, 1.25, 1.5, 2];

  final int lectureId;
  final StudyCoachApi api;
  final AudioPlayer _player = AudioPlayer();
  Future<bool>? _loading;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;

  /// True while sound is playing; false when paused or played to the end.
  Stream<bool> get playingStream => _player.playerStateStream.map(
    (state) =>
        state.playing && state.processingState != ProcessingState.completed,
  );

  bool get _isFinished => _player.processingState == ProcessingState.completed;
  Stream<double> get speedStream => _player.speedStream;

  /// Plays or pauses. False when the recording couldn't be loaded.
  Future<bool> togglePlay() async {
    if (_isFinished) {
      await _player.seek(Duration.zero);
      unawaited(_player.play());
      return true;
    }
    if (_player.playing) {
      await _player.pause();
      return true;
    }
    if (!await _ensureLoaded()) {
      return false;
    }
    unawaited(_player.play());
    return true;
  }

  /// Jumps to [seconds] from the start and plays from there. False when the
  /// recording couldn't be loaded.
  Future<bool> playFrom(double seconds) async {
    if (!await _ensureLoaded()) {
      return false;
    }
    await _player.seek(Duration(milliseconds: (seconds * 1000).round()));
    if (!_player.playing || _isFinished) {
      unawaited(_player.play());
    }
    return true;
  }

  /// Moves to [position] without changing play or pause.
  Future<void> seek(Duration position) async {
    if (await _ensureLoaded()) {
      await _player.seek(position);
    }
  }

  /// Switches to the next speed in [speeds], wrapping around.
  Future<void> nextSpeed() async {
    final index = speeds.indexOf(_player.speed);
    await _player.setSpeed(speeds[(index + 1) % speeds.length]);
  }

  Future<void> dispose() => _player.dispose();

  Future<bool> _ensureLoaded() => _loading ??= _load();

  Future<bool> _load() async {
    try {
      final row = await api.getLectureAudio(lectureId);
      final url = row['url'] as String?;
      if (url == null || url.isEmpty) {
        _loading = null;
        return false;
      }
      await _player.setUrl(url);
      return true;
    } on Object catch (error) {
      developer.log('lecture audio failed: $error', name: 'lecture_player');
      _loading = null;
      return false;
    }
  }
}

/// One player per lecture; stopped and released when no screen or chat card
/// shows that lecture any more.
final ProviderFamily<LecturePlayer, int> lecturePlayerProvider = Provider
    .autoDispose
    .family<LecturePlayer, int>((ref, lectureId) {
      final player = LecturePlayer(
        lectureId: lectureId,
        api: ref.watch(studyCoachApiProvider),
      );
      ref.onDispose(() => unawaited(player.dispose()));
      return player;
    });
