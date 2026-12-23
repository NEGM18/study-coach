import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:study_coach/features/chat/domain/spoken_answer.dart';

/// Records one spoken question for the coach.
abstract interface class QuestionRecorder {
  /// The MIME type of the bytes [stop] returns.
  String get contentType;

  Future<bool> hasPermission();

  Future<void> start();

  /// The recorded audio, or null when nothing was recorded.
  Future<List<int>?> stop();

  /// Stops and throws the recording away.
  Future<void> cancel();

  Future<void> dispose();
}

/// Reads coach answers aloud with the phone's own text-to-speech voices.
abstract interface class CoachSpeaker {
  /// Completes when the whole [text] has been spoken or [stop] is called.
  Future<void> speak(String text, SpeechLanguage language);

  Future<void> stop();
}

/// AAC in an .m4a file, 16 kHz mono: small, and the same format as lectures
/// recorded on the upload screen, which the server already transcribes.
class DeviceQuestionRecorder implements QuestionRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  String? _path;

  @override
  String get contentType => 'audio/mp4';

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start() async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/question_${DateTime.now().millisecondsSinceEpoch}.m4a';
    _path = path;
    await _recorder.start(
      const RecordConfig(bitRate: 32000, sampleRate: 16000, numChannels: 1),
      path: path,
    );
  }

  @override
  Future<List<int>?> stop() async {
    final path = await _recorder.stop() ?? _path;
    _path = null;
    if (path == null) {
      return null;
    }
    final file = File(path);
    if (!file.existsSync()) {
      return null;
    }
    final bytes = await file.readAsBytes();
    unawaited(file.delete().then((_) {}, onError: (Object _) {}));
    return bytes;
  }

  @override
  Future<void> cancel() async {
    _path = null;
    await _recorder.cancel();
  }

  @override
  Future<void> dispose() => _recorder.dispose();
}

class DeviceCoachSpeaker implements CoachSpeaker {
  final FlutterTts _tts = FlutterTts();
  Future<void>? _setUp;

  /// Egyptian Arabic first; phones that lack it usually have another Arabic.
  static const Map<SpeechLanguage, List<String>> voices =
      <SpeechLanguage, List<String>>{
        SpeechLanguage.arabic: <String>['ar-EG', 'ar-SA', 'ar'],
        SpeechLanguage.english: <String>['en-US', 'en-GB', 'en'],
      };

  Future<void> _ensureSetUp() => _setUp ??= () async {
    await _tts.awaitSpeakCompletion(true);
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // After recording, iOS keeps the session in record mode; play through
      // the speaker, not the earpiece.
      await _tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playAndRecord,
        <IosTextToSpeechAudioCategoryOptions>[
          IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
          IosTextToSpeechAudioCategoryOptions.allowBluetooth,
        ],
      );
    }
  }();

  @override
  Future<void> speak(String text, SpeechLanguage language) async {
    await _ensureSetUp();
    for (final voice in voices[language]!) {
      if (await _tts.isLanguageAvailable(voice) == true) {
        await _tts.setLanguage(voice);
        break;
      }
    }
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}

final questionRecorderProvider = Provider<QuestionRecorder>((ref) {
  final recorder = DeviceQuestionRecorder();
  ref.onDispose(() => unawaited(recorder.dispose()));
  return recorder;
});

final coachSpeakerProvider = Provider<CoachSpeaker>((ref) {
  final speaker = DeviceCoachSpeaker();
  ref.onDispose(() => unawaited(speaker.stop()));
  return speaker;
});
