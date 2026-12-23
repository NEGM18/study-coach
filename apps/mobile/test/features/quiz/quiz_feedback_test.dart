import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/data/quiz_service.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/quiz/presentation/quiz_feedback_card.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const QuizQuestion _question = QuizQuestion(
  id: 7,
  topicId: 3,
  stem: 'How many conditions does a deadlock need?',
  choices: <String>['Two', 'Three', 'Four', 'One'],
  hint: 'Count what the professor lists.',
  hasSource: true,
);

const Map<String, Object?> _gradedJson = <String, Object?>{
  'attempt_id': 1,
  'is_correct': false,
  'correct_index': 2,
  'explanation': '  The lecture lists four conditions.  ',
  'source': <String, Object?>{
    'chunk_id': 'l6-001',
    'lecture_id': 6,
    'lecture_title': 'Lecture 6',
    'text': 'A deadlock needs four conditions.',
    'start_s': 1635.0,
    'end_s': 1660.0,
    'slide_no': null,
    'has_audio': true,
  },
};

Widget _app(AnswerResult result, {List<String>? opened}) {
  final router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: QuizFeedbackCard(result: result, question: _question),
        ),
      ),
      GoRoute(
        path: '/lectures/:id',
        builder: (context, state) {
          opened?.add(state.uri.toString());
          return const Scaffold(body: Text('lecture'));
        },
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      studyCoachApiProvider.overrideWithValue(
        StudyCoachApi(
          client: ApiClient(apiBaseUrl: 'http://10.0.2.2:8000'),
          store: DemoStore(),
          fallback: DemoFallback(
            mode: DemoMode.offline,
            liveTimeout: const Duration(milliseconds: 50),
            offlineDelay: Duration.zero,
          ),
        ),
      ),
    ],
    child: MaterialApp.router(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
    ),
  );
}

void main() {
  group('reading the API', () {
    test('a question carries its hint but never its explanation', () {
      final question = QuizQuestion.fromJson(const <String, Object?>{
        'question_id': 7,
        'topic_id': 3,
        'stem': '?',
        'choices': <Object?>['a', 'b'],
        'hint': '  Look at slide 3. ',
        'has_source': true,
      });
      expect(question.hint, 'Look at slide 3.');
      expect(question.hasSource, isTrue);
      final old = QuizQuestion.fromJson(const <String, Object?>{
        'question_id': 8,
        'hint': '   ',
      });
      expect(old.hint, isNull);
      expect(old.hasSource, isFalse);
    });

    test('a graded answer carries the key, the why and the source', () {
      final result = AnswerResult.fromJson(_gradedJson);
      expect(result.isCorrect, isFalse);
      expect(result.correctIndex, 2);
      expect(result.explanation, 'The lecture lists four conditions.');
      expect(result.source?.lectureId, 6);
      expect(result.source?.startS, 1635);
      expect(result.source?.hasAudio, isTrue);
      expect(result.source?.route, '/lectures/6?t=1635.0');
    });

    test('an older server sends none of it; the demo key still fills in', () {
      final result = AnswerResult.fromJson(const <String, Object?>{
        'is_correct': true,
      }, fallbackCorrectIndex: 1);
      expect(result.correctIndex, 1);
      expect(result.explanation, isNull);
      expect(result.source, isNull);
    });

    test('a slide source opens the lecture without a time', () {
      final source = QuizSource.fromJson(const <String, Object?>{
        'lecture_id': 9,
        'lecture_title': 'Slides 9',
        'slide_no': 12,
        'start_s': null,
      });
      expect(source?.slideNo, 12);
      expect(source?.hasAudio, isFalse);
      expect(source?.route, '/lectures/9');
      expect(QuizSource.fromJson('nope'), isNull);
      expect(QuizSource.fromJson(const <String, Object?>{}), isNull);
    });

    test('the demo grades with an explanation and the exact moment', () {
      final store = DemoStore();
      final first = demoQuestions.first;
      expect(first.toJson().containsKey('explanation'), isFalse);
      expect(first.toJson()['has_source'], isTrue);
      final graded = store.recordAttempt(<String, Object?>{
        'question_id': first.questionId,
        'attempt_order': 1,
        'selected_index': 0,
      });
      final result = AnswerResult.fromJson(graded);
      expect(result.correctIndex, first.correctIndex);
      expect(result.explanation, isNotNull);
      expect(result.source?.startS, first.sourceStartS);
      expect(result.source?.text, isNotEmpty);
    });
  });

  group('QuizFeedbackCard', () {
    testWidgets('shows the right answer, why, and "read this part"', (
      tester,
    ) async {
      await tester.pumpWidget(_app(AnswerResult.fromJson(_gradedJson)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Four'), findsWidgets);
      expect(find.text('The lecture lists four conditions.'), findsOneWidget);
      expect(find.text('Read this part: Lecture 6 · 27:15'), findsOneWidget);
      expect(find.text('Listen from 27:15'), findsOneWidget);
    });

    testWidgets('tapping the source opens the lecture at that moment', (
      tester,
    ) async {
      final opened = <String>[];
      await tester.pumpWidget(
        _app(AnswerResult.fromJson(_gradedJson), opened: opened),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('quiz-source-open')));
      await tester.pumpAndSettle();
      expect(opened, <String>['/lectures/6?t=1635.0']);
    });

    testWidgets('a slide source shows the slide number and no play button', (
      tester,
    ) async {
      final result = AnswerResult.fromJson(const <String, Object?>{
        'is_correct': true,
        'correct_index': 2,
        'explanation': 'Slide 12 lists them.',
        'source': <String, Object?>{
          'lecture_id': 9,
          'lecture_title': 'Slides 9',
          'text': 'Four conditions',
          'slide_no': 12,
        },
      });
      await tester.pumpWidget(_app(result));
      await tester.pumpAndSettle();
      expect(find.text('Read this part: Slides 9 · slide 12'), findsOneWidget);
      expect(find.textContaining('Listen from'), findsNothing);
    });

    testWidgets('an old question keeps the generic line', (tester) async {
      await tester.pumpWidget(
        _app(const AnswerResult(isCorrect: true, correctIndex: null)),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          'From the lecture: the right answer is explained in the summary.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Read this part'), findsNothing);
    });
  });
}
