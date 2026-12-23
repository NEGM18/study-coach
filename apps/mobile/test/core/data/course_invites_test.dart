import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:study_coach/core/data/course_invites.dart';

void main() {
  group('parseInviteCode', () {
    test('reads a typed code in any case, with spaces or a dash', () {
      expect(parseInviteCode('K7QM2XPA'), 'K7QM2XPA');
      expect(parseInviteCode('k7qm2xpa'), 'K7QM2XPA');
      expect(parseInviteCode('  K7QM-2XPA '), 'K7QM2XPA');
      expect(parseInviteCode('k7qm 2xpa'), 'K7QM2XPA');
    });

    test('reads the code out of a pasted invite link', () {
      expect(parseInviteCode('studycoach://app/join/K7QM2XPA'), 'K7QM2XPA');
      expect(
        parseInviteCode('https://coach.example.com/join/k7qm2xpa/?utm=chat'),
        'K7QM2XPA',
      );
      expect(
        parseInviteCode('https://coach.example.com/invite?code=K7QM2XPA'),
        'K7QM2XPA',
      );
    });

    test('finds no code in text that is not an invite', () {
      expect(parseInviteCode(''), isNull);
      expect(parseInviteCode('hello'), isNull);
      expect(parseInviteCode('K7QM2XPA;drop'), isNull);
      expect(parseInviteCode('K7QM/../2XPA'), isNull);
      expect(parseInviteCode('https://coach.example.com/about'), isNull);
      expect(parseInviteCode('studycoach://app/join/'), isNull);
    });
  });

  test('an invite without a link from the server gets the app link', () {
    final invite = CourseInvite.fromJson(const <String, Object?>{
      'course_id': 3,
      'code': 'K7QM2XPA',
    });
    expect(invite.url, 'studycoach://app/join/K7QM2XPA');
    expect(inviteRoutePath(invite.code), '/join/K7QM2XPA');
  });

  test('a held invite is handed back once', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final pending = container.read(pendingInviteProvider.notifier)
      ..hold('K7QM2XPA');
    expect(container.read(pendingInviteProvider), 'K7QM2XPA');
    expect(pending.take(), 'K7QM2XPA');
    expect(pending.take(), isNull);
  });
}
