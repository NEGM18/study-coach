import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/config/app_config.dart';
import 'package:study_coach/core/demo/demo_data.dart';
import 'package:study_coach/core/demo/demo_fallback.dart';
import 'package:study_coach/core/demo/demo_store.dart';
import 'package:study_coach/core/demo/simulated_data_provider.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/reachability.dart';
import 'package:study_coach/core/offline/offline_cache.dart';

export 'package:study_coach/core/demo/demo_data.dart' show Json;

/// One typed entry point for every `/api/v1` call the app makes.
///
/// Each method returns the API's snake_case JSON so feature repositories can
/// parse it with their freezed `fromJson`. When demo mode is on, a slow or
/// failing call returns SIMULATED data from [DemoStore] instead (see
/// lib/core/demo/). With demo mode off this is a thin wrapper over
/// [ApiClient] and errors reach the caller as [ApiException].
/// Writing a deck is one Gemini call on the server; allow it more than the
/// default receive timeout.
const Duration _makeCardsTimeout = Duration(seconds: 100);

class StudyCoachApi {
  new({
    required this.client,
    required this.fallback,
    required this.store,
    this.cache,
  });

  final ApiClient client;
  final DemoFallback fallback;
  final DemoStore store;

  /// Keeps each read's last answer on the phone; without a connection the
  /// saved answer comes back instead of an error (offline mode).
  final OfflineCache? cache;

  Future<List<Json>> getCourses() => fallback.run(
    operation: 'GET /courses',
    live: () => _cachedList('courses', () => _getList('/courses')),
    simulated: store.courses,
  );

  Future<List<Json>> getTopics(int courseId) => fallback.run(
    operation: 'GET /courses/$courseId/topics',
    live: () => _cachedList(
      'topics:$courseId',
      () => _getList('/courses/$courseId/topics'),
    ),
    simulated: () => store.topics(courseId),
  );

  /// Adds a subject that isn't in the catalog; the server drafts its topics
  /// and joins the student to it. Never simulated while the API is in use: a
  /// made-up course would refuse every upload.
  Future<Json> createCourse(String name) => fallback.run(
    operation: 'POST /courses',
    timeout: const Duration(seconds: 45),
    isLiveOnly: true,
    live: () => _post('/courses', data: <String, Object?>{'name': name}),
    simulated: () => store.createCourse(name),
  );

  /// Joins the signed-in student to a course, so its topics, lectures and
  /// plan become readable. Safe to repeat. Never simulated while the API is in
  /// use: the app would show a course the server then refuses uploads for.
  Future<Json> joinCourse(int courseId) => fallback.run(
    operation: 'POST /courses/$courseId/join',
    isLiveOnly: true,
    live: () => _post('/courses/$courseId/join'),
    simulated: () => <String, Object?>{
      'course_id': courseId,
      'role': 'student',
    },
  );

  /// The course's invite code and link, for a member to share with
  /// classmates. The server makes it on first use. Live only in fallback mode:
  /// a made-up code shared with a classmate would not work.
  Future<Json> getCourseInvite(int courseId) => fallback.run(
    operation: 'GET /courses/$courseId/invite',
    isLiveOnly: true,
    live: () => _getMap('/courses/$courseId/invite'),
    simulated: () => store.courseInvite(courseId),
  );

  /// The course an invite code opens, with `is_member` for the caller.
  Future<Json> getInvite(String code) => fallback.run(
    operation: 'GET /invites/$code',
    isLiveOnly: true,
    live: () => _getMap('/invites/${Uri.encodeComponent(code)}'),
    simulated: () => store.inviteCourse(code),
  );

  /// Joins the course an invite code opens. Safe to repeat.
  Future<Json> joinByInvite(String code) => fallback.run(
    operation: 'POST /invites/$code/join',
    isLiveOnly: true,
    live: () => _post('/invites/${Uri.encodeComponent(code)}/join'),
    simulated: () => store.joinByInvite(code),
  );

  /// Asks the coach a free question about [courseId]. The server answers
  /// with Gemini, grounded in the course's lectures. Always asks the real
  /// API in fallback mode; on failure it throws and the chat says the coach
  /// couldn't be reached, instead of answering with an unrelated lecture.
  Future<Json> askCoach({
    required int courseId,
    required String message,
    List<Json> history = const <Json>[],
  }) => fallback.run(
    operation: 'POST /chat',
    timeout: const Duration(seconds: 45),
    isLiveOnly: true,
    live: () => _post(
      '/chat',
      data: <String, Object?>{
        'course_id': courseId,
        'message': message,
        'history': history,
      },
    ),
    simulated: () => <String, Object?>{'answer': ''},
  );

  /// Turns a spoken question into text, with the same transcription rules
  /// the server uses for lecture audio. Returns `text` (empty when nothing
  /// was heard) and `lang` (`ar`, `en` or `mixed`). Always asks the real API
  /// in fallback mode; a failure throws and the chat says so.
  Future<Json> transcribeQuestion({
    required int courseId,
    required List<int> bytes,
    required String contentType,
  }) => fallback.run(
    operation: 'POST /chat/transcribe',
    timeout: const Duration(seconds: 45),
    isLiveOnly: true,
    live: () => _post(
      '/chat/transcribe',
      data: Stream<List<int>>.value(bytes),
      query: <String, dynamic>{'course_id': courseId},
      options: Options(
        contentType: contentType,
        headers: <String, Object>{Headers.contentLengthHeader: bytes.length},
      ),
    ),
    simulated: () => <String, Object?>{'text': '', 'lang': 'mixed'},
  );

  /// `score` is null when no topic is assessed: show "No score yet", not 0%.
  Future<Json> getReadiness(int courseId, List<int> topicIds) => fallback.run(
    operation: 'GET /courses/$courseId/readiness',
    live: () => _cachedMap(
      'readiness:$courseId:${topicIds.join(',')}',
      () => _getMap(
        '/courses/$courseId/readiness',
        query: <String, dynamic>{'topic_ids': topicIds},
      ),
    ),
    simulated: () => store.readiness(courseId, topicIds),
  );

  /// Newest first.
  Future<List<Json>> getCourseLectures(int courseId) => fallback.run(
    operation: 'GET /lectures?course_id=$courseId',
    live: () => _cachedList(
      'lectures:$courseId',
      () => _getList(
        '/lectures',
        query: <String, dynamic>{'course_id': courseId},
      ),
    ),
    simulated: () => store.lectures(courseId),
  );

  /// Uploads a lecture file. [contentType] is e.g. `audio/mp4` or
  /// `application/pdf`; the API checks it against [sourceType].
  ///
  /// One request for the whole file: used when the API has no resumable
  /// uploads yet (see [startLectureUpload]). [onSendProgress] reports bytes
  /// really sent.
  Future<Json> uploadLecture({
    required int courseId,
    required String title,
    required String sourceType,
    required List<int> bytes,
    required String contentType,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) => fallback.run(
    operation: 'POST /lectures',
    // Real uploads of long recordings take a while on mobile data.
    timeout: const Duration(minutes: 5),
    // A failed upload shows an error; never a simulated lecture in its place.
    isLiveOnly: true,
    live: () => _post(
      '/lectures',
      data: Stream<List<int>>.value(bytes),
      query: <String, dynamic>{
        'course_id': courseId,
        'title': title,
        'source_type': sourceType,
      },
      options: Options(
        contentType: contentType,
        headers: <String, Object>{Headers.contentLengthHeader: bytes.length},
      ),
      onSendProgress: onSendProgress,
      cancelToken: cancelToken,
    ),
    simulated: () => store.enqueueLecture(
      courseId: courseId,
      title: title,
      sourceType: sourceType,
    ),
  );

  /// Starts a resumable upload of [size] bytes (`POST /lectures/uploads`).
  /// Returns `upload_id`, `part_size`, `parts_total` and `missing_parts`.
  /// Older APIs answer 404: send the file with [uploadLecture] instead.
  Future<Json> startLectureUpload({
    required int courseId,
    required String title,
    required String sourceType,
    required String contentType,
    required int size,
  }) => _liveOnly(
    'POST /lectures/uploads',
    () => _post(
      '/lectures/uploads',
      query: <String, dynamic>{
        'course_id': courseId,
        'title': title,
        'source_type': sourceType,
        'size': size,
      },
      options: Options(contentType: contentType),
    ),
  );

  /// What the server holds of an upload: `received_bytes`, `missing_parts`.
  Future<Json> getLectureUpload(String uploadId) => _liveOnly(
    'GET /lectures/uploads/{id}',
    () => _getMap('/lectures/uploads/$uploadId'),
  );

  /// Sends part [index]; sending it again replaces it.
  Future<void> putLectureUploadPart({
    required String uploadId,
    required int index,
    required List<int> bytes,
    required String contentType,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) => _liveOnly('PUT /lectures/uploads/{id}/parts/$index', () async {
    await client.put<Object?>(
      '/lectures/uploads/$uploadId/parts/$index',
      data: Stream<List<int>>.value(bytes),
      options: Options(
        contentType: contentType,
        headers: <String, Object>{Headers.contentLengthHeader: bytes.length},
      ),
      onSendProgress: onSendProgress,
      cancelToken: cancelToken,
    );
  });

  /// Joins the parts and queues the lecture; answers like [uploadLecture].
  /// Safe to repeat after a lost answer.
  Future<Json> completeLectureUpload({
    required String uploadId,
    required String title,
  }) => _liveOnly(
    'POST /lectures/uploads/{id}/complete',
    () => _post(
      '/lectures/uploads/$uploadId/complete',
      query: <String, dynamic>{'title': title},
    ),
  );

  /// The student cancelled: the server drops the parts it has.
  Future<void> cancelLectureUpload(String uploadId) =>
      _liveOnly('DELETE /lectures/uploads/{id}', () async {
        await client.delete<Object?>('/lectures/uploads/$uploadId');
      });

  /// Uploads have no simulated answer: in demo mode they still need the
  /// real API, and the caller handles the error.
  Future<T> _liveOnly<T>(String operation, Future<T> Function() live) =>
      fallback.run(
        operation: operation,
        isLiveOnly: true,
        timeout: const Duration(minutes: 5),
        live: live,
        simulated: () => throw UnsupportedError('$operation needs the API'),
      );

  Future<Json> getLecture(int lectureId) => fallback.run(
    operation: 'GET /lectures/$lectureId',
    live: () =>
        _cachedMap('lecture:$lectureId', () => _getMap('/lectures/$lectureId')),
    simulated: () => store.lecture(lectureId),
  );

  /// "Try again" on a lecture whose processing failed
  /// (`POST /lectures/{id}/retry`). The server runs the same file through
  /// every stage again; after a few tries it answers 429 and the app asks for
  /// a clearer file. Always asks the real API in fallback mode: a sample
  /// answer would show a retry that never ran.
  Future<Json> retryLecture(int lectureId) => fallback.run(
    operation: 'POST /lectures/$lectureId/retry',
    isLiveOnly: true,
    live: () => _post('/lectures/$lectureId/retry'),
    simulated: () => <String, Object?>{
      'lecture_id': lectureId,
      'status': 'processing',
      'stage': 'queued',
    },
  );

  Future<Json> getLectureSummary(int lectureId) => fallback.run(
    operation: 'GET /lectures/$lectureId/summary',
    live: () => _cachedMap(
      'summary:$lectureId',
      () => _getMap('/lectures/$lectureId/summary'),
    ),
    simulated: () => store.summary(lectureId),
  );

  /// The lecture's ordered text excerpts (`GET /lectures/{id}/chunks`):
  /// transcript segments for audio, slide or page text for slides and PDFs.
  /// Each row has `start_s`, `end_s` (null for slides) and `text`.
  Future<List<Json>> getLectureTranscript(int lectureId) => fallback.run(
    operation: 'GET /lectures/$lectureId/chunks',
    live: () => _cachedList(
      'chunks:$lectureId',
      () => _getList('/lectures/$lectureId/chunks'),
    ),
    simulated: () => store.transcript(lectureId),
  );

  /// A private link to a recorded lecture's audio (`url`, `content_type`,
  /// `expires_in` seconds). Demo lectures have no recording: `url` is null.
  Future<Json> getLectureAudio(int lectureId) => fallback.run(
    operation: 'GET /lectures/$lectureId/audio',
    live: () => _getMap('/lectures/$lectureId/audio'),
    simulated: () => <String, Object?>{'lecture_id': lectureId, 'url': null},
  );

  Future<List<Json>> getLectureQuestions(int lectureId) => fallback.run(
    operation: 'GET /lectures/$lectureId/questions',
    live: () => _cachedList(
      'questions:$lectureId',
      () => _getList('/lectures/$lectureId/questions'),
    ),
    simulated: () => store.questions(lectureId),
  );

  /// The questions of a new quiz (`GET /quiz-questions`) by lecture, topic,
  /// whole course or placement. [query] has `scope` and `course_id`,
  /// `lecture_id`, `topic_id` (comma separated) and `count` as needed. The
  /// answer has `questions`, plus `requested` and `available` counts.
  Future<Json> getQuizQuestions(Map<String, dynamic> query) => fallback.run(
    operation: 'GET /quiz-questions',
    live: () => _getMap('/quiz-questions', query: query),
    simulated: () => store.quizQuestions(query),
  );

  /// The lecture's generated flashcards in order (`GET /lectures/{id}/flashcards`).
  /// Each row has `front`, `back`, and the `chunk_id`, `start_s` and
  /// `slide_no` of the excerpt its answer comes from. Empty until made.
  Future<List<Json>> getLectureFlashcards(int lectureId) => fallback.run(
    operation: 'GET /lectures/$lectureId/flashcards',
    live: () => _cachedList(
      'flashcards:$lectureId',
      () => _getList('/lectures/$lectureId/flashcards'),
    ),
    simulated: () => store.flashcards(lectureId),
  );

  /// Asks the server to write flashcards for a finished lecture that has none
  /// yet, such as one processed before cards existed. Returns the deck, which
  /// can be empty when the lecture teaches too little. Always asks the real
  /// API in fallback mode: a sample deck would look like cards made from the
  /// student's own lecture.
  Future<List<Json>> makeLectureFlashcards(int lectureId) => fallback.run(
    operation: 'POST /lectures/$lectureId/flashcards',
    timeout: _makeCardsTimeout,
    isLiveOnly: true,
    live: () => _postList(
      '/lectures/$lectureId/flashcards',
      options: Options(receiveTimeout: _makeCardsTimeout),
    ),
    simulated: () => store.flashcards(lectureId),
  );

  /// Keeps the student's "I know it" or "review again" pick on one card
  /// (`POST /flashcards/{id}/reviews`). The answer's `review` has the card's
  /// `box` and the `due_on` day it comes back. Always asks the real API in
  /// fallback mode, so a pick that wasn't saved never looks saved.
  Future<Json> reviewFlashcard(int cardId, {required bool isKnown}) =>
      fallback.run(
        operation: 'POST /flashcards/$cardId/reviews',
        isLiveOnly: true,
        live: () => _post(
          '/flashcards/$cardId/reviews',
          data: <String, Object?>{'is_known': isKnown},
        ),
        simulated: () => store.reviewFlashcard(cardId, isKnown: isKnown),
      );

  /// Cards due for review today or earlier across the student's courses
  /// (`GET /flashcards/due`), longest overdue first, each with its
  /// `lecture_id` and `lecture_title`.
  Future<List<Json>> getDueFlashcards({int? courseId}) => fallback.run(
    operation: 'GET /flashcards/due',
    live: () => _getList(
      '/flashcards/due',
      query: courseId == null ? null : <String, dynamic>{'course_id': courseId},
    ),
    simulated: store.dueFlashcards,
  );

  /// [attempt] has the `QuizAttemptRequest` fields: `question_id`,
  /// `attempt_order`, `selected_index`, and optionally `response_time_ms`,
  /// `attempt_count`, `hint_count`.
  Future<Json> recordQuizAttempt(Json attempt) => fallback.run(
    operation: 'POST /quiz-attempts',
    live: () => _post('/quiz-attempts', data: attempt),
    simulated: () => store.recordAttempt(attempt),
  );

  /// One topic for the topic screen (`GET /courses/{cid}/topics/{tid}`):
  /// `mastery`, `history` (oldest first), `change` (`from`, `to`),
  /// `attempts`, `correct` and up to three lecture `quotes`.
  Future<Json> getTopicDetail(int courseId, int topicId) => fallback.run(
    operation: 'GET /courses/$courseId/topics/$topicId',
    live: () => _getMap('/courses/$courseId/topics/$topicId'),
    simulated: () => store.topicDetail(courseId, topicId),
  );

  Future<List<Json>> getMastery(int courseId) => fallback.run(
    operation: 'GET /mastery',
    live: () => _cachedList(
      'mastery:$courseId',
      () =>
          _getList('/mastery', query: <String, dynamic>{'course_id': courseId}),
    ),
    simulated: () => store.mastery(courseId),
  );

  Future<List<Json>> getStudyPlan(int courseId) => fallback.run(
    operation: 'GET /study-plan',
    live: () => _cachedList(
      'plan:$courseId',
      () => _getList(
        '/study-plan',
        query: <String, dynamic>{'course_id': courseId},
      ),
    ),
    simulated: () => store.studyPlan(courseId),
  );

  /// The student's plan and this month's fair-use usage (`GET /usage`):
  /// `plan`, `resets_on` and `metrics` rows with `metric`, `used`, `limit`
  /// (null for no limit) and `remaining`. Demo mode has no usage to show, so
  /// it simulates an empty answer and the app hides the usage card.
  Future<Json> getUsage() => fallback.run(
    operation: 'GET /usage',
    live: () => _getMap('/usage'),
    simulated: () => <String, Object?>{},
  );

  /// The plan as days (`GET /study-plan/week`): every course's plan spread
  /// over the next 7 days up to its exam, inside the daily minutes, plus the
  /// latest `change` and its reason (null when nothing changed lately). The
  /// arguments are only for the simulated plan; the server reads its own.
  Future<Json> getWeekPlan({
    List<int> courseIds = const <int>[],
    Map<int, DateTime> examDates = const <int, DateTime>{},
    int dailyMinutes = 60,
  }) => fallback.run(
    operation: 'GET /study-plan/week',
    live: () => _getMap('/study-plan/week'),
    simulated: () => store.weekPlan(
      courseIds: courseIds,
      examDates: examDates,
      dailyMinutes: dailyMinutes,
    ),
  );

  /// The student's profile, exam dates, streak and last 7 days' minutes.
  ///
  /// Always asks the real API in fallback mode: a simulated profile would
  /// overwrite the student's own name and dates. Offline demo mode answers
  /// with an empty map, which callers ignore.
  Future<Json> getProfile() => fallback.run(
    operation: 'GET /me',
    isLiveOnly: true,
    live: () => _cachedMap('me', () => _getMap('/me')),
    simulated: () => <String, Object?>{},
  );

  /// Changes `display_name`, `locale` or `daily_minutes`; returns the profile.
  Future<Json> updateProfile(Json changes) => fallback.run(
    operation: 'PATCH /me',
    isLiveOnly: true,
    live: () => _send('PATCH', '/me', data: changes),
    simulated: () => <String, Object?>{},
  );

  /// Deletes the student's account on the server (`DELETE /me`): their
  /// progress and the lectures only they can see. Lectures shared with a
  /// class stay for classmates. Live only: a simulated "deleted" would claim
  /// data was removed when it wasn't.
  Future<Json> deleteAccount() => fallback.run(
    operation: 'DELETE /me',
    isLiveOnly: true,
    live: () =>
        _send('DELETE', '/me', data: <String, Object?>{'confirm': 'DELETE'}),
    simulated: () => <String, Object?>{'deleted': true},
  );

  /// Saves the final exam day of [courseId] (`YYYY-MM-DD`).
  Future<Json> setExamDate(int courseId, String examOn) => fallback.run(
    operation: 'PUT /exam-dates/$courseId',
    isLiveOnly: true,
    live: () => _send(
      'PUT',
      '/exam-dates/$courseId',
      data: <String, Object?>{'exam_on': examOn},
    ),
    simulated: () => <String, Object?>{
      'course_id': courseId,
      'exam_on': examOn,
    },
  );

  Future<Json> clearExamDate(int courseId) => fallback.run(
    operation: 'DELETE /exam-dates/$courseId',
    isLiveOnly: true,
    live: () => _send('DELETE', '/exam-dates/$courseId'),
    simulated: () => <String, Object?>{'course_id': courseId},
  );

  /// Counts something studied today (a plan task, quiz or lecture) toward
  /// the streak; returns the new streak and week.
  Future<Json> addStudySession({
    required String source,
    required String sourceKey,
    int? courseId,
    int minutes = 0,
  }) => fallback.run(
    operation: 'POST /study-sessions',
    isLiveOnly: true,
    live: () => _post(
      '/study-sessions',
      data: <String, Object?>{
        'source': source,
        'source_key': sourceKey,
        'course_id': courseId,
        'minutes': minutes,
      },
    ),
    simulated: () => <String, Object?>{},
  );

  /// Saves a finished quiz once per [sourceKey]; returns the history totals.
  Future<Json> addQuizResult({
    required int courseId,
    required String title,
    required int questionCount,
    required int correctCount,
    required String sourceKey,
    int? lectureId,
    int? elapsedSeconds,
  }) => fallback.run(
    operation: 'POST /quiz-results',
    isLiveOnly: true,
    live: () => _post(
      '/quiz-results',
      data: <String, Object?>{
        'course_id': courseId,
        'lecture_id': ?lectureId,
        'title': title,
        'question_count': questionCount,
        'correct_count': correctCount,
        'elapsed_s': ?elapsedSeconds,
        'source_key': sourceKey,
      },
    ),
    simulated: () => <String, Object?>{},
  );

  /// The summary over every finished quiz and the newest [limit] quizzes.
  Future<Json> getQuizResults({int? courseId, int limit = 50}) => fallback.run(
    operation: 'GET /quiz-results',
    isLiveOnly: true,
    live: () => _getMap(
      '/quiz-results',
      query: <String, dynamic>{'course_id': ?courseId, 'limit': limit},
    ),
    simulated: () => <String, Object?>{},
  );

  /// Takes back today's session with this key, such as an unchecked task.
  Future<Json> removeStudySession({
    required String source,
    required String sourceKey,
  }) => fallback.run(
    operation: 'DELETE /study-sessions',
    isLiveOnly: true,
    live: () => _send(
      'DELETE',
      '/study-sessions',
      query: <String, dynamic>{'source': source, 'source_key': sourceKey},
    ),
    simulated: () => <String, Object?>{},
  );

  /// The student's notices, newest first, with `unread_count`. The server
  /// writes them (lecture ready or failed, plan updated, exam soon).
  Future<Json> getNotifications({int limit = 50}) => fallback.run(
    operation: 'GET /notifications',
    live: () =>
        _getMap('/notifications', query: <String, dynamic>{'limit': limit}),
    simulated: store.notifications,
  );

  /// Marks [ids] read, or every notice when null; returns `unread_count`.
  Future<Json> markNotificationsRead([List<int>? ids]) => fallback.run(
    operation: 'POST /notifications/read',
    live: () => _post(
      '/notifications/read',
      data: ids == null
          ? <String, Object?>{}
          : <String, Object?>{'notification_ids': ids},
    ),
    simulated: () => store.markNoticesRead(ids),
  );

  Future<List<Json>> _getList(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response = await client.get<List<dynamic>>(
      path,
      queryParameters: query,
    );
    return <Json>[
      for (final row in response.data ?? const <dynamic>[])
        Map<String, Object?>.from(row as Map),
    ];
  }

  /// Runs [live] and saves its answer; when the server can't be reached,
  /// answers with the saved copy if there is one.
  Future<T> _cached<T>(
    String key,
    Future<T> Function() live,
    T Function(Object saved) decode,
  ) async {
    final cache = this.cache;
    if (cache == null) {
      return await live();
    }
    try {
      final value = await live();
      // Saved in the background: the answer never waits on the disk, and a
      // full disk only loses the offline copy.
      unawaited(
        Future<void>(() => cache.write(key, value)).catchError((Object _) {}),
      );
      return value;
    } on Object catch (error) {
      if (!isConnectionProblem(error)) {
        rethrow;
      }
      Object? saved;
      try {
        saved = await cache.read(key);
      } on Object {
        saved = null;
      }
      if (saved == null) {
        rethrow;
      }
      return decode(saved);
    }
  }

  Future<Json> _cachedMap(String key, Future<Json> Function() live) =>
      _cached(key, live, (saved) => Map<String, Object?>.from(saved as Map));

  Future<List<Json>> _cachedList(
    String key,
    Future<List<Json>> Function() live,
  ) => _cached(
    key,
    live,
    (saved) => <Json>[
      for (final row in saved as List<Object?>)
        Map<String, Object?>.from(row! as Map),
    ],
  );

  Future<Json> _getMap(String path, {Map<String, dynamic>? query}) async {
    final response = await client.get<Map<String, dynamic>>(
      path,
      queryParameters: query,
    );
    return Map<String, Object?>.from(
      response.data ?? const <String, Object?>{},
    );
  }

  Future<List<Json>> _postList(String path, {Options? options}) async {
    final response = await client.post<List<dynamic>>(path, options: options);
    return <Json>[
      for (final row in response.data ?? const <dynamic>[])
        Map<String, Object?>.from(row as Map),
    ];
  }

  Future<Json> _post(
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    Options? options,
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) async {
    final response = await client.post<Map<String, dynamic>>(
      path,
      data: data,
      queryParameters: query,
      options: options,
      onSendProgress: onSendProgress,
      cancelToken: cancelToken,
    );
    return Map<String, Object?>.from(
      response.data ?? const <String, Object?>{},
    );
  }

  Future<Json> _send(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
  }) async {
    final response = switch (method) {
      'PUT' => await client.put<Map<String, dynamic>>(
        path,
        data: data,
        queryParameters: query,
      ),
      'PATCH' => await client.patch<Map<String, dynamic>>(
        path,
        data: data,
        queryParameters: query,
      ),
      _ => await client.delete<Map<String, dynamic>>(
        path,
        data: data,
        queryParameters: query,
      ),
    };
    return Map<String, Object?>.from(
      response.data ?? const <String, Object?>{},
    );
  }
}

/// DEMO MODE: one simulated backend per app session, so quiz answers and
/// uploads persist while the app runs.
final demoStoreProvider = Provider<DemoStore>((ref) => DemoStore());

final studyCoachApiProvider = Provider<StudyCoachApi>((ref) {
  final config = ref.watch(appConfigProvider);
  final simulatedData = ref.read(simulatedDataProvider.notifier);
  return StudyCoachApi(
    client: ref.watch(apiClientProvider),
    store: ref.watch(demoStoreProvider),
    cache: ref.watch(offlineCacheProvider),
    fallback: DemoFallback(
      mode: config.demoMode,
      liveTimeout: config.demoApiTimeout,
      onSimulated: (_, _) => simulatedData.markUsed(),
    ),
  );
});
