import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/demo/demo_store.dart';

void main() {
  test('readiness has no score until a topic is assessed', () {
    final store = DemoStore();
    final readiness = store.readiness(demoCourseId, const <int>[]);
    expect(readiness['score'], isNull);
    expect(readiness['coverage'], 0.0);
    expect(readiness['assessed_topic_count'], 0);
    expect(readiness['topic_count'], 5);
  });

  test('a quiz answer updates mastery, readiness and the study plan', () {
    final store = DemoStore();
    final question = demoQuestions.first;
    final result = store.recordAttempt(<String, Object?>{
      'question_id': question.questionId,
      'attempt_order': 1,
      'selected_index': question.correctIndex,
    });
    expect(result['is_correct'], isTrue);
    expect(result['topic_id'], question.topicId);

    final mastery = store.mastery(demoCourseId).single;
    expect(mastery['topic_id'], question.topicId);
    expect(mastery['mastery'], closeTo(2 / 3, 1e-9));

    final readiness = store.readiness(demoCourseId, const <int>[]);
    expect(readiness['score'], closeTo(2 / 3, 1e-9));
    expect(readiness['coverage'], closeTo(1 / 5, 1e-9));

    final plan = store.studyPlan(demoCourseId);
    expect(plan.map((item) => item['position']), <int>[1, 2, 3, 4, 5]);
    expect(plan.first['action'], 'assess');
    expect(
      plan.firstWhere((item) => item['topic_id'] == question.topicId)['action'],
      'practice',
    );
  });

  test('a wrong answer is graded wrong', () {
    final store = DemoStore();
    final question = demoQuestions.first;
    final result = store.recordAttempt(<String, Object?>{
      'question_id': question.questionId,
      'attempt_order': 1,
      'selected_index': (question.correctIndex + 1) % question.choices.length,
    });
    expect(result['is_correct'], isFalse);
  });

  test('an upload moves from pending to processing to done', () {
    var now = DateTime.utc(2026, 12, 14, 10);
    final store = DemoStore(clock: () => now);
    final queued = store.enqueueLecture(
      courseId: demoCourseId,
      title: 'Lecture 5: Graphs',
      sourceType: 'audio',
    );
    final lectureId = queued['lecture_id']! as int;
    expect(queued['status'], 'pending');
    expect(store.lecture(lectureId)['status'], 'pending');

    now = now.add(DemoStore.pendingFor);
    expect(store.lecture(lectureId)['status'], 'processing');

    now = now.add(DemoStore.processingFor);
    expect(store.lecture(lectureId)['status'], 'done');
    expect(
      store.lectures(demoCourseId).map((lecture) => lecture['lecture_id']),
      contains(lectureId),
    );
  });

  test('questions never expose the correct answer', () {
    final store = DemoStore();
    for (final question in store.questions(demoLectureId)) {
      // The hint is sent before answering; the key, explanation and source
      // only come back with the graded answer.
      expect(question.keys, <String>[
        'question_id',
        'topic_id',
        'stem',
        'choices',
        'hint',
        'has_source',
      ]);
    }
  });

  test('offline demo invites open and join a demo course', () {
    final store = DemoStore();
    final code = store.courseInvite(2)['code']! as String;
    expect(store.inviteCourse(code.toLowerCase())['course_id'], 2);
    expect(store.joinByInvite(code)['course_id'], 2);
    expect(() => store.inviteCourse('NOPENOPE'), throwsA(isA<Object>()));
  });

  test('the week plan spreads work over 7 days inside the daily minutes', () {
    final store = DemoStore(clock: () => DateTime(2026, 12, 23, 10));
    final week = store.weekPlan(
      courseIds: const <int>[demoCourseId],
      examDates: <int, DateTime>{demoCourseId: DateTime(2026, 12, 27)},
      dailyMinutes: 20,
    );
    final days = (week['days']! as List<Object?>).cast<Json>();
    expect(days, hasLength(7));
    expect(days.first['date'], '2026-12-23');
    expect(days[4]['exams'], <int>[demoCourseId]);
    for (final day in days.skip(4)) {
      expect(day['tasks'], isEmpty);
    }
    expect(week['change'], isNull);
  });

  test('a quiz that moves the week plan is the reason for the change', () {
    final store = DemoStore(clock: () => DateTime(2026, 12, 23, 10));
    Json week() => store.weekPlan(
      courseIds: const <int>[demoCourseId],
      examDates: const <int, DateTime>{},
      dailyMinutes: 30,
    );
    week();
    final question = demoQuestions.first;
    for (var i = 0; i < 3; i++) {
      store.recordAttempt(<String, Object?>{
        'question_id': question.questionId,
        'attempt_order': i + 1,
        'selected_index': (question.correctIndex + 1) % 4,
      });
    }
    final change = week()['change']! as Json;
    final reason = change['reason']! as Json;
    final results = (reason['quiz_results']! as List<Object?>).cast<Json>();
    expect(results.single['topic_id'], question.topicId);
    expect(results.single['correct'], 0);
    expect(results.single['total'], 3);
    expect(change['items'], isNotEmpty);
    // Shown again unchanged until something else moves the plan.
    expect((week()['change']! as Json)['change_id'], change['change_id']);
  });
}
