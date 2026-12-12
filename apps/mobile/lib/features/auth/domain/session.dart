import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final sessionProvider = Provider<Session>(
  (ref) => throw StateError('Missing session'),
);

enum AuthProblem implements Exception {
  invalid,
  taken,
  offline,
  slowDown,
  weak,
  unconfirmed,
  failed,
}

abstract class Session extends ChangeNotifier {
  String? get userId;
  String? get name;
  Future<void> signIn(String email, String password);
  Future<void> register(String name, String email, String password);
  Future<void> signOut();
}

class AuthController extends ChangeNotifier {
  new(this.session);
  final Session session;
  bool registering = false;
  bool busy = false;
  bool sent = false;
  AuthProblem? problem;
  bool _alive = true;
  void toggle() {
    if (busy) return;
    registering = !registering;
    problem = null;
    sent = false;
    notifyListeners();
  }

  static bool validEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim());
  Future<void> submit(String name, String email, String password) async {
    if (busy) return;
    busy = true;
    problem = null;
    sent = false;
    notifyListeners();
    try {
      if (registering) {
        await session.register(name.trim(), email.trim(), password);
        if (session.userId == null) {
          sent = true;
          registering = false;
        }
      } else {
        await session.signIn(email.trim(), password);
      }
    } on AuthProblem catch (e) {
      problem = e;
    } on Exception {
      problem = AuthProblem.failed;
    } finally {
      busy = false;
      if (_alive) notifyListeners();
    }
  }

  @override
  void dispose() {
    _alive = false;
    super.dispose();
  }
}
