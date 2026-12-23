/// What a notice is about. The server writes each kind (migration 0016).
enum NoticeKind {
  /// A lecture the student uploaded finished processing.
  lectureReady,

  /// Processing of an uploaded lecture failed.
  lectureFailed,

  /// A quiz answer changed the order or the actions of the study plan.
  planUpdated,

  /// An exam is 7, 3 or 1 days away, or today.
  examSoon;

  static NoticeKind? parse(String? value) => switch (value) {
    'lecture_ready' => lectureReady,
    'lecture_failed' => lectureFailed,
    'plan_updated' => planUpdated,
    'exam_soon' => examSoon,
    _ => null,
  };

  String get wire => switch (this) {
    lectureReady => 'lecture_ready',
    lectureFailed => 'lecture_failed',
    planUpdated => 'plan_updated',
    examSoon => 'exam_soon',
  };
}

/// One row of `GET /notifications`.
class AppNotice {
  const new({
    required this.id,
    required this.kind,
    required this.createdAt,
    this.courseId,
    this.lectureId,
    this.data = const <String, Object?>{},
    this.isRead = false,
  });

  /// Reads one row; null for a kind this app version doesn't know.
  static AppNotice? fromRow(Map<String, Object?> row) {
    final kind = NoticeKind.parse(row['kind'] as String?);
    final id = (row['notification_id'] as num?)?.toInt();
    if (kind == null || id == null) {
      return null;
    }
    final data = row['data'];
    return AppNotice(
      id: id,
      kind: kind,
      courseId: (row['course_id'] as num?)?.toInt(),
      lectureId: (row['lecture_id'] as num?)?.toInt(),
      data: data is Map ? Map<String, Object?>.from(data) : const {},
      createdAt:
          DateTime.tryParse(row['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      isRead: row['is_read'] == true || row['read_at'] != null,
    );
  }

  static List<AppNotice> fromRows(List<Map<String, Object?>> rows) =>
      <AppNotice>[for (final row in rows) ?AppNotice.fromRow(row)];

  final int id;
  final NoticeKind kind;
  final int? courseId;
  final int? lectureId;

  /// Details for the text: `lecture_title`, `topic_name`, `exam_on`, ...
  final Map<String, Object?> data;
  final DateTime createdAt;
  final bool isRead;

  String? get lectureTitle => _text('lecture_title');

  String? get topicName => _text('topic_name');

  /// The plan action of the quiz topic after the change (`practice`, ...).
  String? get planAction => _text('action');

  /// The topic's step in the new plan, 1 first.
  int? get planPosition => (data['position'] as num?)?.toInt();

  /// The topic's mastery after the answer, 0 to 1.
  double? get mastery => (data['mastery'] as num?)?.toDouble();

  /// The exam day of an exam notice.
  DateTime? get examOn {
    final value = data['exam_on'];
    return value is String ? DateTime.tryParse(value) : null;
  }

  /// Days from [today] to the exam, counted on calendar days.
  int? daysUntilExam(DateTime today) {
    final exam = examOn;
    if (exam == null) {
      return null;
    }
    final day = DateTime(today.year, today.month, today.day);
    return DateTime(exam.year, exam.month, exam.day).difference(day).inDays;
  }

  /// The screen a tap opens.
  String get route => switch (kind) {
    NoticeKind.lectureReady || NoticeKind.lectureFailed =>
      lectureId == null ? '/courses' : '/lectures/$lectureId',
    NoticeKind.planUpdated => '/plan',
    NoticeKind.examSoon => '/progress',
  };

  AppNotice markedRead() => AppNotice(
    id: id,
    kind: kind,
    createdAt: createdAt,
    courseId: courseId,
    lectureId: lectureId,
    data: data,
    isRead: true,
  );

  String? _text(String key) {
    final value = data[key];
    if (value is! String) {
      return null;
    }
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// The list and its unread count.
class NoticeFeed {
  const new({
    required this.items,
    required this.unreadCount,
    this.isAvailable = true,
  });

  /// Reads `GET /notifications`.
  factory fromJson(Map<String, Object?> json) {
    final rows = json['items'];
    return NoticeFeed(
      items: AppNotice.fromRows(<Map<String, Object?>>[
        if (rows is List)
          for (final row in rows)
            if (row is Map) Map<String, Object?>.from(row),
      ]),
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      isAvailable: json['is_available'] != false,
    );
  }

  static const NoticeFeed empty = NoticeFeed(
    items: <AppNotice>[],
    unreadCount: 0,
  );

  final List<AppNotice> items;
  final int unreadCount;

  /// False while the server has no notifications table yet.
  final bool isAvailable;

  /// The feed after the student opened [id].
  NoticeFeed markRead(int id) {
    final wasUnread = items.any((notice) => notice.id == id && !notice.isRead);
    return NoticeFeed(
      items: items
          .map((notice) => notice.id == id ? notice.markedRead() : notice)
          .toList(),
      unreadCount: wasUnread && unreadCount > 0 ? unreadCount - 1 : unreadCount,
      isAvailable: isAvailable,
    );
  }

  NoticeFeed markAllRead() => NoticeFeed(
    items: <AppNotice>[for (final notice in items) notice.markedRead()],
    unreadCount: 0,
    isAvailable: isAvailable,
  );
}
