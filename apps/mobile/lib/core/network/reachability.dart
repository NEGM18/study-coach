import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/api_exception.dart';

/// True when [error] means the server couldn't be reached (no network, a
/// timeout), not that it answered with an error.
bool isConnectionProblem(Object error) {
  if (error is TimeoutException || error is SocketException) {
    return true;
  }
  if (error is ApiException) {
    return error.kind == ApiErrorKind.timeout ||
        error.kind == ApiErrorKind.connection ||
        error.kind == ApiErrorKind.unknown;
  }
  return false;
}

/// What every API call learns about the connection: it reached the server,
/// or it couldn't. The connectivity check listens to these instead of
/// polling the phone's network settings, so "online" means our API answers.
class Reachability {
  final StreamController<bool> _changes = StreamController<bool>.broadcast();
  bool? _last;

  /// The latest report, or null before any call.
  bool? get last => _last;

  /// Each change between reachable and not.
  Stream<bool> get changes => _changes.stream;

  void report({required bool isReachable}) {
    if (_last == isReachable) {
      return;
    }
    _last = isReachable;
    _changes.add(isReachable);
  }

  Future<void> dispose() => _changes.close();
}

final reachabilityProvider = Provider<Reachability>((ref) {
  final reachability = Reachability();
  ref.onDispose(reachability.dispose);
  return reachability;
});
