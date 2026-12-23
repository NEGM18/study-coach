import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/study_coach_api.dart';
import 'package:study_coach/features/chat/domain/chat_message.dart';
import 'package:study_coach/features/chat/presentation/chat_cards.dart';
import 'package:study_coach/features/usage/data/usage_repository.dart';
import 'package:study_coach/features/usage/domain/usage_summary.dart';
import 'package:study_coach/features/usage/presentation/usage_card.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

const Json _usage = <String, Object?>{
  'plan': 'pilot',
  'price_egp': 0,
  'period_start': '2026-12-01',
  'resets_on': '2027-01-01',
  'metrics': <Object?>[
    {'metric': 'lecture_minutes', 'used': 120, 'limit': 600, 'remaining': 480},
    {'metric': 'quiz_generations', 'used': 40, 'limit': 40, 'remaining': 0},
    {'metric': 'coach_messages', 'used': 7, 'limit': null, 'remaining': null},
  ],
};

const Json _limitBody = <String, Object?>{
  'detail': "You have used this month's coach messages (300 of 300).",
  'code': 'usage_limit_reached',
  'metric': 'coach_messages',
  'used': 300,
  'limit': 300,
  'resets_on': '2027-01-01',
};

class _Backend implements HttpClientAdapter {
  new(this.status, this.body);

  final int status;
  final Object body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromBytes(
    Uint8List.fromList(utf8.encode(jsonEncode(body))),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

StudyCoachApi _api(int status, Object body, {DemoMode mode = DemoMode.off}) =>
    StudyCoachApi(
      client: ApiClient(
        apiBaseUrl: 'http://10.0.2.2:8000',
        httpClientAdapter: _Backend(status, body),
      ),
      fallback: DemoFallback(
        mode: mode,
        liveTimeout: const Duration(seconds: 1),
        offlineDelay: Duration.zero,
      ),
      store: DemoStore(),
    );

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  test('a 429 usage_limit_reached answer carries the limit', () async {
    final api = _api(429, _limitBody);
    try {
      await api.askCoach(courseId: 1, message: 'what is a heap?');
      fail('expected an ApiException');
    } on ApiException catch (error) {
      final limit = error.usageLimit!;
      expect(limit.metric, 'coach_messages');
      expect(limit.used, 300);
      expect(limit.limit, 300);
      expect(limit.resetsOn, DateTime(2027));
    }
  });

  test('other errors are not usage limits', () async {
    final api = _api(429, <String, Object?>{'detail': 'Too many requests'});
    await expectLater(
      api.askCoach(courseId: 1, message: 'hi'),
      throwsA(
        isA<ApiException>().having((e) => e.usageLimit, 'usageLimit', isNull),
      ),
    );
    expect(UsageLimit.of(StateError('x')), isNull);
  });

  test('the usage summary reads every metric and its limit', () async {
    final summary = (await UsageRepository(_api(200, _usage)).load())!;
    expect(summary.plan, 'pilot');
    expect(summary.resetsOn, DateTime(2027));
    expect(summary.metrics.map((m) => m.metric), <String>[
      'lecture_minutes',
      'quiz_generations',
      'coach_messages',
    ]);
    expect(summary.metrics[0].fraction, 0.2);
    expect(summary.metrics[1].isUsedUp, isTrue);
    expect(summary.metrics[2].limit, isNull);
    expect(summary.metrics[2].fraction, isNull);
  });

  test('demo mode shows no usage instead of made-up numbers', () async {
    final api = _api(500, <String, Object?>{}, mode: DemoMode.offline);
    expect(await UsageRepository(api).load(), isNull);
  });

  testWidgets('the usage card shows what is left and when it resets', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const UsageCard(),
        overrides: [
          usageProvider.overrideWith(
            (ref) async => UsageSummary.fromJson(_usage),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("This month's usage"), findsOneWidget);
    expect(find.text('Lecture minutes'), findsOneWidget);
    expect(find.text('120 of 600'), findsOneWidget);
    expect(find.text('40 of 40'), findsOneWidget);
    expect(find.text('7 · no limit'), findsOneWidget);
    expect(find.text('Resets on Jan 1, 2027'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
  });

  testWidgets('a coach reply stopped by the limit explains it', (tester) async {
    final message = ChatMessage(
      id: 1,
      isUser: false,
      sentAt: DateTime(2026, 12, 23),
      reply: CoachReplyKind.grounded,
      courseId: 1,
      usageLimit: UsageLimit.fromResponse(429, _limitBody),
    );
    await tester.pumpWidget(_app(CoachReply(message: message)));
    await tester.pumpAndSettle();

    expect(find.text("You've reached this month's limit"), findsOneWidget);
    expect(
      find.text(
        "Questions to the coach: you've used 300 of 300 this month. "
        'Your allowance resets on Jan 1, 2027.',
      ),
      findsOneWidget,
    );
  });
}
