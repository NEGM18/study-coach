// DEMO MODE: temporary. See lib/core/demo/demo_mode.dart.
import 'dart:async';
import 'dart:developer' as developer;

import 'package:study_coach/core/demo/demo_mode.dart';
import 'package:study_coach/core/network/api_exception.dart';

/// Called each time a simulated response is served.
typedef SimulatedListener = void Function(String operation, Object? reason);

/// Runs a real API call and falls back to simulated data when demo mode
/// allows it.
///
/// After a live call fails, live calls are skipped for [retryLiveAfter] so a
/// dead backend costs one timeout, not one per screen.
class DemoFallback {
  new({
    required this.mode,
    required this.liveTimeout,
    this.retryLiveAfter = const Duration(seconds: 60),
    this.offlineDelay = const Duration(milliseconds: 400),
    this.onSimulated,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DemoMode mode;
  final Duration liveTimeout;
  final Duration retryLiveAfter;
  final Duration offlineDelay;
  final SimulatedListener? onSimulated;
  final DateTime Function() _clock;
  DateTime? _skipLiveUntil;

  /// Returns the live result, or the simulated one when demo mode is on and
  /// the live call is slow, fails, or is skipped.
  ///
  /// [timeout] overrides [liveTimeout] for slow calls such as uploads.
  ///
  /// With [isLiveOnly], fallback mode always tries the real API and lets its
  /// error through instead of answering with simulated data. Use it where a
  /// simulated answer would look like a real result about the user's own
  /// input, such as an upload they recorded or a question they asked.
  Future<T> run<T>({
    required String operation,
    required Future<T> Function() live,
    required T Function() simulated,
    Duration? timeout,
    bool isLiveOnly = false,
  }) async {
    switch (mode) {
      case DemoMode.off:
        return await live();
      case DemoMode.offline:
        await Future<void>.delayed(offlineDelay);
        return await _simulate(operation, simulated, 'offline mode');
      case DemoMode.fallback:
        if (isLiveOnly) {
          return await live().timeout(timeout ?? liveTimeout);
        }
        return await _tryLive(
          operation,
          live,
          simulated,
          timeout ?? liveTimeout,
        );
    }
  }

  /// For calls the real API has no endpoint for yet. Always simulated unless
  /// demo mode is off, in which case it throws [UnsupportedError].
  Future<T> simulatedOnly<T>({
    required String operation,
    required T Function() simulated,
  }) async {
    if (!mode.isEnabled) {
      throw UnsupportedError('$operation has no API endpoint yet');
    }
    await Future<void>.delayed(offlineDelay);
    return await _simulate(operation, simulated, 'no API endpoint yet');
  }

  Future<T> _tryLive<T>(
    String operation,
    Future<T> Function() live,
    T Function() simulated,
    Duration timeout,
  ) async {
    final skipUntil = _skipLiveUntil;
    if (skipUntil != null && _clock().isBefore(skipUntil)) {
      return await _simulate(operation, simulated, 'live API recently failed');
    }
    try {
      final result = await live().timeout(timeout);
      _skipLiveUntil = null;
      return result;
    } on Object catch (error) {
      // A 4xx answer (e.g. no summary yet) means the backend is up, so
      // only this call is simulated; outages skip the API for a while.
      if (!_isClientError(error)) {
        _skipLiveUntil = _clock().add(retryLiveAfter);
      }
      return await _simulate(operation, simulated, error);
    }
  }

  Future<T> _simulate<T>(
    String operation,
    T Function() simulated,
    Object? reason,
  ) async {
    developer.log(
      'Serving SIMULATED data for $operation ($reason)',
      name: 'study_coach.demo',
    );
    // Notify after the current build so listeners may update providers.
    scheduleMicrotask(() => onSimulated?.call(operation, reason));
    return simulated();
  }
}

bool _isClientError(Object error) {
  if (error is! ApiException) {
    return false;
  }
  final status = error.statusCode;
  return status != null &&
      status >= 400 &&
      status < 500 &&
      status != 401 &&
      status != 408 &&
      status != 429;
}
