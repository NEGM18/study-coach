import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/flashcards/presentation/flashcards_screen.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const int _lectureId = 7;

const List<Json> _madeCards = <Json>[
  {
    'card_id': 31,
    'position': 1,
    'front': 'What does the inorder traversal of a BST return?',
    'back': 'The keys in ascending order.',
    'chunk_id': 'l7_c004',
    'start_s': 84.6,
    'slide_no': null,
  },
  {
    'card_id': 32,
    'position': 2,
    'front': 'Where do smaller keys go?',
    'back': 'Into the left subtree.',
    'chunk_id': 'l7_s002',
    'start_s': null,
    'slide_no': 2,
  },
];

/// The real API, answered in memory: a finished lecture with no cards until
/// `POST /lectures/7/flashcards` writes them.
class _Backend implements HttpClientAdapter {
  new({
    this.status = 'done',
    this.made = _madeCards,
    this.isOverLimit = false,
    this.cards = const <Json>[],
  });

  final String status;
  final List<Json> made;

  /// `POST /flashcards` answers 429: this month's generations are used up.
  final bool isOverLimit;
  final List<String> calls = <String>[];

  /// The `is_known` of each saved pick, in order.
  final List<bool> picks = <bool>[];
  List<Json> cards;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final call = '${options.method} ${options.uri.path}';
    calls.add(call);
    final Object body;
    if (call.endsWith('/lectures/$_lectureId')) {
      body = <String, Object?>{
        'lecture_id': _lectureId,
        'course_id': 1,
        'title': 'Binary search trees',
        'source_type': 'audio',
        'status': status,
        'created_at': '2026-12-20T10:00:00Z',
      };
    } else if (call.startsWith('GET') && call.endsWith('/flashcards')) {
      body = cards;
    } else if (call.startsWith('POST') && call.endsWith('/reviews')) {
      final pick = options.data as Map<String, Object?>;
      picks.add(pick['is_known']! as bool);
      body = <String, Object?>{
        'card_id': 0,
        'review': <String, Object?>{
          'box': pick['is_known'] == true ? 2 : 1,
          'is_known': pick['is_known'],
          'due_on': '2026-12-24',
          'review_count': 1,
        },
        'is_due': false,
      };
    } else if (call.startsWith('POST') &&
        call.endsWith('/flashcards') &&
        isOverLimit) {
      return ResponseBody.fromString(
        jsonEncode(<String, Object?>{
          'detail': 'limit',
          'code': 'usage_limit_reached',
          'metric': 'quiz_generations',
          'used': 40,
          'limit': 40,
          'resets_on': '2027-01-01',
        }),
        429,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>[Headers.jsonContentType],
        },
      );
    } else if (call.startsWith('POST') && call.endsWith('/flashcards')) {
      cards = made;
      body = made;
    } else {
      return ResponseBody.fromString('{"detail":"Not found"}', 404);
    }
    return ResponseBody.fromBytes(
      Uint8List.fromList(utf8.encode(jsonEncode(body))),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _app(_Backend backend) => ProviderScope(
  overrides: [
    studyCoachApiProvider.overrideWithValue(
      StudyCoachApi(
        client: ApiClient(
          apiBaseUrl: 'http://10.0.2.2:8000',
          httpClientAdapter: backend,
        ),
        fallback: DemoFallback(
          mode: DemoMode.off,
          liveTimeout: const Duration(seconds: 1),
        ),
        store: DemoStore(),
      ),
    ),
  ],
  child: const MaterialApp(
    locale: Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: FlashcardsScreen(lectureId: _lectureId),
  ),
);

void main() {
  testWidgets('a finished lecture without cards has them made on request', (
    tester,
  ) async {
    final backend = _Backend();
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();

    expect(find.text('No flashcards for this lecture yet'), findsOneWidget);
    expect(backend.calls, isNot(contains(startsWith('POST'))));

    await tester.tap(find.text('Make flashcards'));
    await tester.pumpAndSettle();

    expect(backend.calls.where((c) => c.startsWith('POST')), <String>[
      'POST /api/v1/lectures/$_lectureId/flashcards',
    ]);
    expect(
      find.text('What does the inorder traversal of a BST return?'),
      findsOneWidget,
    );
    expect(find.text('1/2'), findsOneWidget);

    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Where do smaller keys go?'));
    await tester.pumpAndSettle();
    expect(find.text('Into the left subtree.'), findsOneWidget);
    expect(find.text('Source · slide 2'), findsOneWidget);
  });

  testWidgets('a lecture that is still processing asks to wait, not make', (
    tester,
  ) async {
    final backend = _Backend(status: 'processing');
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();

    expect(find.text('The lecture is still processing'), findsOneWidget);
    expect(find.text('Make flashcards'), findsNothing);
  });

  testWidgets('says so when the lecture teaches too little for cards', (
    tester,
  ) async {
    final backend = _Backend(made: const <Json>[]);
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Make flashcards'));
    await tester.pumpAndSettle();

    expect(find.text('No flashcards'), findsOneWidget);
    expect(find.text('Make flashcards'), findsNothing);
  });

  testWidgets("says which limit stopped it when this month's are used up", (
    tester,
  ) async {
    final backend = _Backend(isOverLimit: true);
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Make flashcards'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text(
        "Quizzes and flashcards made: you've used 40 of 40 this month. "
        'Your allowance resets on Jan 1, 2027.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('each pick is saved, and the deck opens on cards due today', (
    tester,
  ) async {
    final backend = _Backend(
      cards: <Json>[
        {..._madeCards.first, 'review': null, 'is_due': false},
        {
          ..._madeCards.last,
          'review': <String, Object?>{
            'box': 1,
            'is_known': false,
            'due_on': '2026-12-23',
            'review_count': 1,
          },
          'is_due': true,
        },
      ],
    );
    await tester.pumpWidget(_app(backend));
    await tester.pumpAndSettle();

    // The card marked "review again" yesterday comes first.
    expect(find.text('Where do smaller keys go?'), findsOneWidget);
    expect(find.text('1 due today'), findsOneWidget);

    await tester.tap(find.text('I know it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review again'));
    await tester.pumpAndSettle();

    expect(backend.calls.where((c) => c.endsWith('/reviews')), <String>[
      'POST /api/v1/flashcards/32/reviews',
      'POST /api/v1/flashcards/31/reviews',
    ]);
    expect(backend.picks, <bool>[true, false]);
    expect(find.text("We'll review them tomorrow"), findsOneWidget);
  });
}
