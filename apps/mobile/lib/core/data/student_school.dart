import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The student's university and faculty, shown under their name on the
/// profile ("New Mansoura University · Engineering"). Free text the student
/// types; saved on the server as part of `/me` (migration 0024).
class StudentSchool {
  const new({this.university = '', this.faculty = ''});

  final String university;
  final String faculty;

  bool get isEmpty => university.isEmpty && faculty.isEmpty;

  /// "University · Faculty", or whichever one is set.
  String get label => <String>[
    university,
    faculty,
  ].where((part) => part.isNotEmpty).join(' · ');
}

/// Holds the school for this app session. ProfileSync fills it from the
/// server and saves changes back.
class StudentSchoolController extends Notifier<StudentSchool> {
  @override
  StudentSchool build() => const StudentSchool();

  /// Replaces the school with the server's (or the student's new) values.
  void apply({required String university, required String faculty}) => state =
      StudentSchool(university: university.trim(), faculty: faculty.trim());
}

final studentSchoolProvider =
    NotifierProvider<StudentSchoolController, StudentSchool>(
      StudentSchoolController.new,
    );
