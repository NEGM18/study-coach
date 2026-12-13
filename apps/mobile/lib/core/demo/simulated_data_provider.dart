// DEMO MODE: temporary. See lib/core/demo/demo_mode.dart.
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True once any screen has been served simulated data in this session.
/// The demo banner uses it to say so honestly.
class SimulatedDataNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void markUsed() {
    if (!state) {
      state = true;
    }
  }
}

final simulatedDataProvider = NotifierProvider<SimulatedDataNotifier, bool>(
  SimulatedDataNotifier.new,
);
