import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/widgets/study_widgets.dart';
import 'package:study_coach/features/quiz/presentation/quiz_feedback_card.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

void main() {
  const question = QuizQuestion(
    id: 11,
    topicId: 2,
    stem: 'Deadlock?',
    choices: <String>['Yes', 'No'],
  );
  const saved = AnswerResult(
    isCorrect: false,
    correctIndex: null,
    isSaved: true,
  );

  testWidgets('an answer saved offline says so instead of wrong', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: QuizFeedbackCard(result: saved, question: question),
        ),
      ),
    );
    expect(find.text('Answer saved on your phone'), findsOneWidget);
    expect(
      find.text("We'll check it when you're back online."),
      findsOneWidget,
    );
  });

  test('the picked choice stays picked, not marked wrong', () {
    expect(choiceStateFor(1, 1, saved), ChoiceState.selected);
    expect(choiceStateFor(0, 1, saved), ChoiceState.idle);
  });
}
