import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/quiz/data/explanations_repository.dart';
import 'package:study_coach/features/quiz/domain/answer_explanation.dart';
import 'package:study_coach/features/quiz/presentation/explanation_choice.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

class _MockHttpClientAdapter extends Mock implements HttpClientAdapter;

class _FakeRequestOptions extends Fake implements RequestOptions;

ResponseBody _jsonResponse(Object body) => ResponseBody.fromBytes(
  Uint8List.fromList(utf8.encode(jsonEncode(body))),
  200,
  headers: <String, List<String>>{
    Headers.contentTypeHeader: <String>[Headers.jsonContentType],
  },
);

const Map<String, Object?> _pairJson = <String, Object?>{
  'question_id': 7,
  'ask_preference': true,
  'explanations': <Object?>[
    <String, Object?>{
      'explanation_id': 101,
      'label': 'A',
      'style': 'step_by_step',
      'text': 'BFS keeps a queue of neighbors, so it finishes one level first.',
    },
    <String, Object?>{
      'explanation_id': 102,
      'label': 'B',
      'style': 'analogy',
      'text':
          'Like a line at the bank: the first node to join is visited first.',
    },
  ],
  'source': <String, Object?>{
    'lecture_id': 8,
    'lecture_title': 'Lecture 8',
    'slide_no': 6,
  },
  'status': 'ok',
};

/// Stands in for the API: returns [result] and records every pick.
class _FakeRepository implements ExplanationsRepository {
  new(this.result, {this.isPickFailing = false});

  final AnswerExplanation result;
  final bool isPickFailing;
  final List<(int, int, int)> picks = <(int, int, int)>[];
  final List<String> langs = <String>[];

  @override
  Future<AnswerExplanation> explain(int questionId, {required String lang}) {
    langs.add(lang);
    return Future<AnswerExplanation>.syncValue(result);
  }

  @override
  Future<void> recordPick({
    required int questionId,
    required int chosenId,
    required int rejectedId,
  }) async {
    if (isPickFailing) {
      throw Exception('offline');
    }
    picks.add((questionId, chosenId, rejectedId));
  }
}

Widget _app(_FakeRepository repository, {Locale locale = const Locale('en')}) {
  return ProviderScope(
    overrides: [explanationsRepositoryProvider.overrideWithValue(repository)],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: const Scaffold(body: ExplanationChoice(questionId: 7)),
    ),
  );
}

void main() {
  setUpAll(() => registerFallbackValue(_FakeRequestOptions()));

  group('AnswerExplanation.fromJson', () {
    test('reads a pair with its source', () {
      final value = AnswerExplanation.fromJson(_pairJson);
      expect(value.isAskingPreference, isTrue);
      expect(value.options.map((o) => o.label), <String>['A', 'B']);
      expect(value.options.last.style, 'analogy');
      expect(value.lectureTitle, 'Lecture 8');
      expect(value.slideNo, 6);
    });

    test('drops broken rows and never asks with fewer than two', () {
      final value = AnswerExplanation.fromJson(<String, Object?>{
        'question_id': 7,
        'ask_preference': true,
        'explanations': <Object?>[
          <String, Object?>{'explanation_id': 101, 'text': 'ok'},
          <String, Object?>{'explanation_id': 0, 'text': 'no id'},
          'not a map',
        ],
      });
      expect(value.options, hasLength(1));
      expect(value.isAskingPreference, isFalse);
      expect(value.lectureTitle, isNull);
      expect(
        AnswerExplanation.fromJson(const <String, Object?>{}).isEmpty,
        isTrue,
      );
    });
  });

  group('ExplanationsRepository', () {
    late _MockHttpClientAdapter adapter;

    ExplanationsRepository build(DemoMode mode) => ExplanationsRepository(
      StudyCoachApi(
        client: ApiClient(
          apiBaseUrl: 'http://10.0.2.2:8000',
          httpClientAdapter: adapter,
        ),
        store: DemoStore(),
        fallback: DemoFallback(
          mode: mode,
          liveTimeout: const Duration(milliseconds: 50),
          offlineDelay: Duration.zero,
        ),
      ),
    );

    setUp(() => adapter = _MockHttpClientAdapter());

    test('asks for the explanation in the app language', () async {
      when(() => adapter.fetch(any(), any(), any()))
          .thenAnswer((_) async => _jsonResponse(_pairJson));
      final value = await build(DemoMode.off).explain(7, lang: 'ar');
      expect(value.options, hasLength(2));
      final request =
          verify(() => adapter.fetch(captureAny(), any(), any()))
                  .captured
                  .single
              as RequestOptions;
      expect(request.method, 'POST');
      expect(request.path, endsWith('/quiz-questions/7/explanations'));
      expect(request.data, <String, Object?>{'lang': 'ar'});
    });

    test('sends the pick as (question, chosen, rejected)', () async {
      when(() => adapter.fetch(any(), any(), any()))
          .thenAnswer((_) async => _jsonResponse(<String, Object?>{}));
      await build(DemoMode.off)
          .recordPick(questionId: 7, chosenId: 102, rejectedId: 101);
      final request =
          verify(() => adapter.fetch(captureAny(), any(), any()))
                  .captured
                  .single
              as RequestOptions;
      expect(request.path, endsWith('/explanation-preferences'));
      expect(request.data, <String, Object?>{
        'question_id': 7,
        'chosen_explanation_id': 102,
        'rejected_explanation_id': 101,
      });
    });

    test('offline demo shows no made-up explanation', () async {
      final value = await build(DemoMode.offline).explain(7, lang: 'en');
      expect(value.isEmpty, isTrue);
      verifyNever(() => adapter.fetch(any(), any(), any()));
    });
  });

  group('ExplanationChoice', () {
    testWidgets('asks which is clearer and stores the tap', (tester) async {
      final repository = _FakeRepository(AnswerExplanation.fromJson(_pairJson));
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();

      expect(find.text('Which explanation is clearer?'), findsOneWidget);
      expect(find.text('Both from Lecture 8, slide 6'), findsOneWidget);
      expect(repository.langs, <String>['en']);

      await tester.tap(find.byKey(const ValueKey<String>('pick-B')));
      await tester.pumpAndSettle();

      expect(repository.picks, <(int, int, int)>[(7, 102, 101)]);
      expect(
        find.text("Thanks! I'll explain things more like this."),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>('pick-A')), findsNothing);
    });

    testWidgets('a failed save says so and lets the student pick again', (
      tester,
    ) async {
      final repository = _FakeRepository(
        AnswerExplanation.fromJson(_pairJson),
        isPickFailing: true,
      );
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('pick-A')));
      await tester.pumpAndSettle();

      expect(
        find.text("Couldn't save your choice. Try again."),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey<String>('pick-A')), findsOneWidget);
    });

    testWidgets('shows one explanation in Arabic when not asking', (
      tester,
    ) async {
      final repository = _FakeRepository(
        AnswerExplanation.fromJson(<String, Object?>{
          'question_id': 7,
          'ask_preference': false,
          'explanations': <Object?>[
            <String, Object?>{
              'explanation_id': 101,
              'style': 'analogy',
              'text': 'زي الطابور في البنك.',
            },
          ],
          'source': <String, Object?>{
            'lecture_title': 'المحاضرة 8',
            'slide_no': 6,
          },
        }),
      );
      await tester.pumpWidget(_app(repository, locale: const Locale('ar')));
      await tester.pumpAndSettle();

      expect(repository.langs, <String>['ar']);
      expect(find.text('ليه دي الإجابة'), findsOneWidget);
      expect(find.text('زي الطابور في البنك.'), findsOneWidget);
      expect(find.text('من المحاضرة 8، سلايد 6'), findsOneWidget);
      expect(find.text('أنهي شرح أوضح؟'), findsNothing);
    });

    testWidgets('shows nothing when no explanation could be written', (
      tester,
    ) async {
      final repository = _FakeRepository(AnswerExplanation.unavailable(7));
      await tester.pumpWidget(_app(repository));
      await tester.pumpAndSettle();
      expect(find.byType(Text), findsNothing);
    });
  });
}
