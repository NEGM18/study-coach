import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:study_coach/core/network/api_client.dart';
import 'package:study_coach/core/network/reachability.dart';

enum NetworkStatus {
  online,
  offline;

  bool get isOffline => this == NetworkStatus.offline;
}

/// How often the app checks whether the server is back while offline.
const Duration offlineProbeInterval = Duration(seconds: 10);

/// Online until a call can't reach the server; then offline until the
/// server answers again. While offline it asks `GET /health` every
/// [offlineProbeInterval] and when the app comes back to the screen.
class ConnectivityController extends Notifier<NetworkStatus> {
  StreamSubscription<bool>? _changes;
  Timer? _probe;
  AppLifecycleListener? _lifecycle;
  bool _isProbing = false;

  @override
  NetworkStatus build() {
    final reachability = ref.watch(reachabilityProvider);
    _changes = reachability.changes.listen(_onReport);
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(checkNow()));
    ref.onDispose(() {
      unawaited(_changes?.cancel());
      _probe?.cancel();
      _lifecycle?.dispose();
    });
    return reachability.last == false
        ? NetworkStatus.offline
        : NetworkStatus.online;
  }

  void _onReport(bool isReachable) {
    state = isReachable ? NetworkStatus.online : NetworkStatus.offline;
    if (isReachable) {
      _probe?.cancel();
      _probe = null;
    } else {
      _probe ??= Timer.periodic(
        offlineProbeInterval,
        (_) => unawaited(checkNow()),
      );
    }
  }

  /// Asks the server now; the answer (or its absence) updates the status.
  Future<void> checkNow() async {
    if (_isProbing || state == NetworkStatus.online) {
      return;
    }
    _isProbing = true;
    try {
      await ref.read(apiClientProvider).get<Object?>('/health');
    } on Object {
      // Still offline: the client already reported it.
    } finally {
      _isProbing = false;
    }
  }
}

final connectivityProvider =
    NotifierProvider<ConnectivityController, NetworkStatus>(
      ConnectivityController.new,
    );

/// Hands the status to plain widgets (like the shared error view) that live outside
/// Riverpod. Without one above them, widgets take the app as online.
class NetworkStatusScope extends InheritedWidget {
  const new({
    required this.status,
    required this.onCheckNow,
    required super.child,
    super.key,
  });

  final NetworkStatus status;
  final VoidCallback onCheckNow;

  static NetworkStatusScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NetworkStatusScope>();

  @override
  bool updateShouldNotify(NetworkStatusScope oldWidget) =>
      status != oldWidget.status;
}
