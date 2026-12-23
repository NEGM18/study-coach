import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/features/quiz/presentation/quiz_screens.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

QuizQuestion _question(Object? agreement) =>
    QuizQuestion.fromJson(<String, Object?>{
      'question_id': 1,
      'topic_id': 2,
      'stem': 'Which state can run?',
      'choices': <Object?>['Ready', 'Blocked'],
      'answer_agreement': agreement,
    });

Future<void> _pump(WidgetTester tester, QuizQuestion question) =>
    tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: AnswerCheckMarker(question: question)),
      ),
    );

void main() {
  test('answer_agreement is read from the API and classified', () {
    expect(_question(null).answerAgreement, isNull);
    expect(_question(null).answerCheck, AnswerCheck.unchecked);
    expect(_question(1).answerCheck, AnswerCheck.agreed);
    expect(_question(0.667).answerAgreement, closeTo(0.667, 1e-9));
    expect(_question(0.667).answerCheck, AnswerCheck.mostlyAgreed);
  });

  testWidgets('a fully agreed key shows "Answer checked"', (tester) async {
    await _pump(tester, _question(1.0));
    expect(find.text('Answer checked'), findsOneWidget);
  });

  testWidgets('a majority key shows its agreement', (tester) async {
    await _pump(tester, _question(0.667));
    expect(find.text('Answer 67% agreed'), findsOneWidget);
  });

  testWidgets('an unchecked question shows no marker', (tester) async {
    await _pump(tester, _question(null));
    expect(find.byType(Text), findsNothing);
  });
}
