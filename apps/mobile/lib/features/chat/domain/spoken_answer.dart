/// Which device voice reads a coach answer aloud.
enum SpeechLanguage { arabic, english }

final _arabicLetter = RegExp(r'[\u0600-\u06FF\u0750-\u077F]');
final _latinLetter = RegExp('[A-Za-z]');

/// Arabic when most letters in [text] are Arabic. Answers in Arabic keep
/// technical terms in English, so a majority count, not "any Arabic", picks
/// the voice that reads most of the answer well.
SpeechLanguage speechLanguageOf(String text) {
  final arabic = _arabicLetter.allMatches(text).length;
  final latin = _latinLetter.allMatches(text).length;
  return arabic > 0 && arabic >= latin
      ? SpeechLanguage.arabic
      : SpeechLanguage.english;
}

final _link = RegExp(r'https?://\S+');
final _markup = RegExp('[*#_`>]+');
final _bullet = RegExp(r'^\s*[•\-]\s*', multiLine: true);
final _spaces = RegExp(r'[ \t]+');
final _blankLines = RegExp(r'\n\s*\n+');
final _ending = RegExp(r'[.!?؟:،,]$');

/// The answer as it should be read aloud: no links, bullets or markdown
/// symbols, and a pause (a full stop) between paragraphs and list items.
String speakableText(String answer) {
  final lines = answer
      .replaceAll(_link, '')
      .replaceAll(_markup, '')
      .replaceAll(_bullet, '')
      .replaceAll(_blankLines, '\n')
      .split('\n')
      .map((line) => line.replaceAll(_spaces, ' ').trim())
      .where((line) => line.isNotEmpty);
  return lines
      .map((line) => _ending.hasMatch(line) ? line : '$line.')
      .join(' ');
}
