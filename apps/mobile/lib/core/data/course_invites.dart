import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:study_coach/core/data/study_models.dart';
import 'package:study_coach/core/network/study_coach_api.dart';

/// Class invite links (presentation: "join from a classmate's invite link").
///
/// A member shares `studycoach://app/join/<code>` (or an https link when the
/// server sets `INVITE_LINK_BASE`) together with the bare code. Opening the
/// link routes to `/join/<code>`; typing the code on the join screen does the
/// same, for apps that don't make the link tappable.

/// The app path an invite opens, for go_router.
String inviteRoutePath(String code) => '/join/$code';

/// The link a member shares when the server sends none.
String defaultInviteUrl(String code) => 'studycoach://app/join/$code';

final RegExp _codeShape = RegExp(r'^[A-Z0-9]{6,12}$');

/// Reads an invite code from what a student typed or pasted: the code
/// itself (any case, with spaces or a dash), or a whole invite link.
/// Returns null when there is no code in it.
String? parseInviteCode(String input) {
  var text = input.trim();
  final link = Uri.tryParse(text);
  if (link != null && link.hasScheme) {
    final segments = link.pathSegments.where((s) => s.isNotEmpty).toList();
    final at = segments.lastIndexOf('join');
    final fromQuery = link.queryParameters['code'];
    if (at >= 0 && at + 1 < segments.length) {
      text = segments[at + 1];
    } else if (fromQuery != null) {
      text = fromQuery;
    } else {
      return null;
    }
  }
  final code = text.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return _codeShape.hasMatch(code) ? code : null;
}

/// A timestamp from the API, or null when it is missing or unreadable.
DateTime? _time(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

/// A count from the API, or null when the server is older than migration 0023.
int? _count(Object? value) => value is num ? value.toInt() : null;

class CourseInvite {
  const new({
    required this.courseId,
    required this.code,
    required this.url,
    this.expiresAt,
  });

  factory fromJson(Json json) {
    final code = json['code'] is String ? json['code']! as String : '';
    final url = json['url'] is String ? json['url']! as String : '';
    return CourseInvite(
      courseId: (json['course_id'] as num?)?.toInt() ?? 0,
      code: code,
      url: url.isNotEmpty ? url : defaultInviteUrl(code),
      expiresAt: _time(json['expires_at']),
    );
  }

  final int courseId;
  final String code;
  final String url;

  /// When the link stops working (links work 7 days); null on older servers.
  final DateTime? expiresAt;
}

/// What an invite opens: the course and whether the student is already in.
class InvitePreview {
  const new({
    required this.code,
    required this.course,
    this.studentCount,
    this.lectureCount,
    this.expiresAt,
  });

  factory fromJson(Json json) => InvitePreview(
    code: json['invite_code'] is String ? json['invite_code']! as String : '',
    course: Course.fromJson(json),
    studentCount: _count(json['student_count']),
    lectureCount: _count(json['lecture_count']),
    expiresAt: _time(json['expires_at']),
  );

  final String code;
  final Course course;

  /// Students in the course and its ready lectures ("38 students · 7
  /// lectures"); null on servers older than migration 0023.
  final int? studentCount;
  final int? lectureCount;
  final DateTime? expiresAt;
}

final FutureProviderFamily<CourseInvite, int> courseInviteProvider =
    FutureProvider.family<CourseInvite, int>((ref, courseId) async {
      final row = await ref
          .watch(studyCoachApiProvider)
          .getCourseInvite(courseId);
      return CourseInvite.fromJson(row);
    });

final FutureProviderFamily<InvitePreview, String> invitePreviewProvider =
    FutureProvider.family<InvitePreview, String>((ref, code) async {
      final row = await ref.watch(studyCoachApiProvider).getInvite(code);
      return InvitePreview.fromJson(row);
    });

/// An invite opened before the student signed in. Sign-in sends them back
/// to it instead of the home screen. Kept in memory for this app session.
class PendingInvite extends Notifier<String?> {
  @override
  String? build() => null;

  // A method, not a setter: it reads as an action at the call site.
  // ignore: use_setters_to_change_properties
  void hold(String code) => state = code;

  /// Returns the held code, if any, and forgets it.
  String? take() {
    final code = state;
    state = null;
    return code;
  }
}

final pendingInviteProvider = NotifierProvider<PendingInvite, String?>(
  PendingInvite.new,
);
