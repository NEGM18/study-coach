import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/features/chat/domain/spoken_answer.dart';

void main() {
  group('speechLanguageOf', () {
    test('Arabic answer with English terms uses the Arabic voice', () {
      expect(
        speechLanguageOf('الـ overfitting معناه إن الموديل حفظ الداتا'),
        SpeechLanguage.arabic,
      );
    });

    test('English answer uses the English voice', () {
      expect(
        speechLanguageOf('Overfitting means the model memorised the data.'),
        SpeechLanguage.english,
      );
    });

    test('no letters falls back to English', () {
      expect(speechLanguageOf('42'), SpeechLanguage.english);
    });
  });

  group('speakableText', () {
    test('drops bullets, markup and links, pausing between lines', () {
      const answer =
          'Short answer\n\n• **First** point\n• Second point, see '
          'https://example.com/x\n\n# Done!';
      expect(
        speakableText(answer),
        'Short answer. First point. Second point, see. Done!',
      );
    });

    test('keeps Arabic punctuation as a pause', () {
      expect(speakableText('ده سؤال؟\nأيوه'), 'ده سؤال؟ أيوه.');
    });
  });
}
