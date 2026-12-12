import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/features/courses/data/focus.dart';
import 'package:study_coach/features/courses/domain/models.dart';

import 'support/fake.dart';

class _Preferences extends Mock implements SharedPreferencesAsync;

void main() {
  test('resume is limited to current enrollments', () {
    final enrolled = [
      for (final id in [4, 7])
        Course(
          courseId: id,
          code: 'CS$id',
          name: 'CS',
          nameAr: '',
          description: '',
        ),
    ];
    expect(focusedCourse(enrolled, 7), enrolled.last);
    expect(focusedCourse(enrolled, 20), enrolled.first);
    expect(focusedCourse(enrolled, null), enrolled.first);
    expect(focusedCourse([], 7), isNull);
  });

  late _Preferences prefs;
  late FakeSession session;
  late ProviderContainer container;
  final stored = <String, int>{};

  ProviderContainer open() => ProviderContainer.test(
    overrides: [
      sessionProvider.overrideWithValue(session),
      courseFocusProvider.overrideWith(() => CourseFocus(prefs)),
    ],
  );

  setUp(() {
    session = FakeSession()..userId = 'first';
    stored.clear();
    prefs = _Preferences();
    when(() => prefs.getInt(any()))
        .thenAnswer((call) async => stored[call.positionalArguments.first]);
    when(() => prefs.setInt(any(), any())).thenAnswer((call) async {
      final args = call.positionalArguments;
      stored[args.first as String] = args.last as int;
    });
    container = open();
  });

  test('selections are immediate, ordered and restored on relaunch', () async {
    final focus = container.read(courseFocusProvider.notifier)..remember(3);
    expect(container.read(courseFocusProvider), 3);
    focus.remember(9);
    expect(container.read(courseFocusProvider), 9);
    await pumpEventQueue();
    expect(stored.values, [9]);

    final relaunched = open();
    expect(relaunched.read(courseFocusProvider), isNull);
    await pumpEventQueue();
    expect(relaunched.read(courseFocusProvider), 9);
  });

  test('sign-out clears focus and signed-out selections are ignored', () async {
    container.read(courseFocusProvider.notifier).remember(5);
    await session.signOut();
    expect(container.read(courseFocusProvider), isNull);
    container.read(courseFocusProvider.notifier).remember(22);
    await session.signIn('second@example.invalid', 'test-only');
    await pumpEventQueue();
    expect(container.read(courseFocusProvider), isNull);
    container.read(courseFocusProvider.notifier).remember(8);
    await pumpEventQueue();
    expect(stored.values, unorderedEquals([5, 8]));
  });

  test('a late read cannot replace a newer selection', () async {
    final pending = Completer<int?>();
    when(() => prefs.getInt(any())).thenAnswer((_) => pending.future);
    expect(container.read(courseFocusProvider), isNull);
    await pumpEventQueue();
    container.read(courseFocusProvider.notifier).remember(9);
    pending.complete(4);
    await pumpEventQueue();
    expect(container.read(courseFocusProvider), 9);
  });

  test('a late read cannot cross an account switch', () async {
    final pending = Completer<int?>();
    when(() => prefs.getInt(any())).thenAnswer((_) => pending.future);
    expect(container.read(courseFocusProvider), isNull);
    await pumpEventQueue();
    when(() => prefs.getInt(any())).thenAnswer((_) async => null);
    await session.signIn('second@example.invalid', 'test-only');
    expect(container.read(courseFocusProvider), isNull);
    pending.complete(4);
    await pumpEventQueue();
    expect(container.read(courseFocusProvider), isNull);
  });

  test('missing storage leaves an in-memory fallback', () async {
    when(() => prefs.getInt(any())).thenThrow(StateError('unavailable'));
    when(() => prefs.setInt(any(), any())).thenThrow(StateError('unavailable'));
    expect(container.read(courseFocusProvider), isNull);
    await pumpEventQueue();
    container.read(courseFocusProvider.notifier).remember(7);
    await pumpEventQueue();
    expect(container.read(courseFocusProvider), 7);
  });
}
