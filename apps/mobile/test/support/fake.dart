import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:study_coach/app.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/features/auth/domain/session.dart';
import 'package:study_coach/features/lectures/data/lectures.dart';
import 'package:study_coach/features/lectures/domain/upload.dart';

class FakeSession extends Session {
  AuthProblem? problem;
  @override
  String? userId;
  @override
  String get name => 'Amr';
  @override
  Future<void> signIn(String email, String password) async {
    if (problem != null) throw problem!;
    userId = 'student';
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    userId = null;
    notifyListeners();
  }

  @override
  Future<void> register(String name, String email, String password) =>
      signIn(email, password);
}

class Fixture implements HttpClientAdapter {
  final session = FakeSession();
  final calls = <RequestOptions>[];
  final problems = <String, int>{};
  final empty = <String>{};
  final attempts = <Json>[];
  final states = ['pending', 'processing', 'done'];
  int networkFailures = 0;
  int statusCount = 0;
  bool uploaded = false;
  bool previousSession = false;
  String file = 'Queues.pdf';
  int length = 3;
  int? holdStatus;
  final uploadBytes = <int>[];
  late final api = ApiClient(
    apiBaseUrl: 'https://example.invalid',
    tokenGetter: () => 'test-token',
    httpClientAdapter: this,
  );
  Widget app({bool signedIn = false}) {
    if (signedIn) session.userId = 'student';
    return StudyCoach(
      session: session,
      api: api,
      overrides: [
        pickerProvider.overrideWithValue(
          () async => XFile.fromData(
            Uint8List.fromList([1, 2, 3]),
            path: file,
            length: length,
          ),
        ),
        pollIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 350),
        ),
      ],
    );
  }

  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    calls.add(options);
    if (options.path == '/lectures' && options.method == 'POST') {
      await stream!.forEach(uploadBytes.addAll);
      uploaded = true;
      return response({'lecture_id': 5, 'status': 'pending', 'job_id': 2}, 202);
    }
    if (options.path == '/quiz-attempts') {
      attempts.add(options.data! as Json);
      if (networkFailures-- > 0) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
      }
    }
    if (holdStatus != null && options.path == '/courses') {
      await Future<void>.delayed(Duration(milliseconds: holdStatus!));
    }
    if (problems.containsKey(options.path)) {
      return response({}, problems[options.path]!);
    }
    if (empty.contains(options.path)) return response([]);
    return response(data(options));
  }

  ResponseBody response(Object body, [int status = 200]) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
  Json lecture(String status) => {
    'lecture_id': 5,
    'course_id': 1,
    'title': 'Queues',
    'source_type': 'pdf',
    'status': status,
    'created_at': '2026-12-12T08:00:00Z',
  };
  Object data(RequestOptions options) {
    final done = attempts.isNotEmpty || previousSession;
    return switch (options.path) {
      '/courses' => [
        for (final (i, c) in [
          ('CS 201', 'Data Structures', 'هياكل البيانات'),
          ('CS 302', 'Operating Systems', 'نظم التشغيل'),
          ('PH 102', 'Applied Physics', 'الفيزياء التطبيقية'),
          ('MA 104', 'Linear Algebra', 'الجبر الخطي'),
        ].indexed)
          {
            'course_id': i + 1,
            'name': c.$2,
            'name_ar': c.$3,
            'description': '',
            'code': c.$1,
          },
      ],
      '/courses/1/topics' => [
        for (final (i, name) in ['Queues', 'Stacks', 'Linked lists'].indexed)
          {'topic_id': i + 1, 'name': name, 'description': 'Core concepts'},
      ],
      '/lectures' => [
        if (uploaded) lecture('done'),
        if (previousSession) ...[
          {...lecture('done'), 'title': 'Stacks and queues', 'lecture_id': 4},
          {
            ...lecture('done'),
            'title': 'Linked lists',
            'lecture_id': 3,
            'source_type': 'audio',
            'created_at': '2026-12-09T11:00:00Z',
          },
          {
            ...lecture('done'),
            'title': 'Introduction to arrays',
            'lecture_id': 2,
            'created_at': '2026-12-04T10:00:00Z',
          },
        ],
      ],
      '/lectures/5' => lecture(
        states[(statusCount++).clamp(0, states.length - 1)],
      ),
      '/lectures/5/summary' => {
        'lecture_id': 5,
        'points': [
          {
            'chunk_id': 'a',
            'text': 'Queues follow a first-in, first-out order.',
          },
        ],
      },
      '/lectures/5/chunks' => [
        {
          'chunk_id': 'a',
          'text': 'First in, first out.',
          'topic_id': 1,
          'slide_no': 3,
          'start_s': null,
          'end_s': null,
        },
      ],
      '/lectures/5/questions' => [
        {
          'question_id': 7,
          'topic_id': 1,
          'stem': 'Which element leaves a queue first?',
          'choices': [
            'The oldest element',
            'The newest element',
            'A random element',
          ],
        },
      ],
      '/quiz-attempts' => {
        'question_id': 7,
        'attempt_order': attempts.last['attempt_order'],
        'is_correct': attempts.last['selected_index'] == 0,
      },
      '/mastery' => [
        if (done) {'topic_id': 1, 'mastery': .67},
      ],
      '/courses/1/readiness' => {
        'score': done ? 0.67 : null,
        'coverage': done ? 1 / 3 : 0,
        'assessed_topic_count': done ? 1 : 0,
        'topic_count': 3,
      },
      '/study-plan' => [
        if (done)
          for (final (i, a) in ['review', 'practice', 'assess'].indexed)
            {
              'position': i + 1,
              'topic_id': i + 1,
              'minutes': 10,
              'action': a,
              'mastery': null,
            },
      ],
      _ => throw StateError('Unexpected route ${options.path}'),
    };
  }
}
