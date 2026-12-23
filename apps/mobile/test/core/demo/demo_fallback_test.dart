import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/network/api_exception.dart';

void main() {
  group('DemoMode.parse', () {
    test('reads known values and defaults to off', () {
      expect(DemoMode.parse('fallback'), DemoMode.fallback);
      expect(DemoMode.parse(' OFFLINE '), DemoMode.offline);
      expect(DemoMode.parse(''), DemoMode.off);
      expect(DemoMode.parse('yes'), DemoMode.off);
    });
  });

  group('DemoFallback', () {
    DemoFallback build(DemoMode mode, {List<String>? simulatedLog}) {
      return DemoFallback(
        mode: mode,
        liveTimeout: const Duration(milliseconds: 50),
        offlineDelay: Duration.zero,
        onSimulated: (operation, _) => simulatedLog?.add(operation),
      );
    }

    test('off mode returns live data and lets errors through', () async {
      final fallback = build(DemoMode.off);
      expect(
        await fallback.run(
          operation: 'op',
          live: () async => 'live',
          simulated: () => 'fake',
        ),
        'live',
      );
      await expectLater(
        fallback.run<String>(
          operation: 'op',
          live: () async => throw StateError('down'),
          simulated: () => 'fake',
        ),
        throwsStateError,
      );
      await expectLater(
        fallback.simulatedOnly(operation: 'op', simulated: () => 'fake'),
        throwsUnsupportedError,
      );
    });

    test(
      'live-only calls ask the real API even while live is skipped',
      () async {
        final log = <String>[];
        final fallback = build(DemoMode.fallback, simulatedLog: log);
        // A slow call starts the skip window for ordinary calls.
        await fallback.run(
          operation: 'slow',
          live: () => Completer<String>().future,
          simulated: () => 'fake',
        );
        final answer = await fallback.run(
          operation: 'POST /chat',
          live: () async => 'live answer',
          simulated: () => 'fake',
          isLiveOnly: true,
        );
        expect(answer, 'live answer');
        await expectLater(
          fallback.run<String>(
            operation: 'POST /chat',
            live: () async => throw StateError('down'),
            simulated: () => 'fake',
            isLiveOnly: true,
          ),
          throwsStateError,
        );
        await Future<void>.delayed(Duration.zero);
        expect(log, <String>['slow']);
      },
    );

    test('fallback mode prefers live data', () async {
      final log = <String>[];
      final fallback = build(DemoMode.fallback, simulatedLog: log);
      final result = await fallback.run(
        operation: 'op',
        live: () async => 'live',
        simulated: () => 'fake',
      );
      await Future<void>.delayed(Duration.zero);
      expect(result, 'live');
      expect(log, isEmpty);
    });

    test(
      'fallback mode simulates when live is slow, then skips live',
      () async {
        final log = <String>[];
        final fallback = build(DemoMode.fallback, simulatedLog: log);
        final slow = await fallback.run(
          operation: 'slow',
          live: () => Completer<String>().future,
          simulated: () => 'fake',
        );
        expect(slow, 'fake');

        var liveCalls = 0;
        final next = await fallback.run(
          operation: 'next',
          live: () async {
            liveCalls++;
            return 'live';
          },
          simulated: () => 'fake',
        );
        await Future<void>.delayed(Duration.zero);
        expect(next, 'fake');
        expect(liveCalls, 0);
        expect(log, <String>['slow', 'next']);
      },
    );

    test(
      'a 4xx answer simulates that call only, without skipping live',
      () async {
        final fallback = build(DemoMode.fallback);
        final missing = await fallback.run<String>(
          operation: 'summary',
          live: () async => throw const ApiException(
            kind: ApiErrorKind.badResponse,
            message: 'not found',
            statusCode: 404,
          ),
          simulated: () => 'fake',
        );
        expect(missing, 'fake');

        final next = await fallback.run<String>(
          operation: 'next',
          live: () async => 'live',
          simulated: () => 'fake',
        );
        expect(next, 'live');
      },
    );

    test('fallback mode simulates when live throws', () async {
      final fallback = build(DemoMode.fallback);
      expect(
        await fallback.run<String>(
          operation: 'op',
          live: () async => throw StateError('500'),
          simulated: () => 'fake',
        ),
        'fake',
      );
    });

    test('offline mode never calls live', () async {
      final fallback = build(DemoMode.offline);
      expect(
        await fallback.run<String>(
          operation: 'op',
          live: () => fail('live called'),
          simulated: () => 'fake',
        ),
        'fake',
      );
    });
  });
}
