// DEMO MODE: temporary scaffolding for the final review and the showcase week.
// Delete lib/core/demo/ and the DEMO_* config keys once every real piece is
// reliable. See "Demo mode" in apps/mobile/README.md.

/// How the app treats our API while demo mode exists.
///
/// Set with `DEMO_MODE` in `config/<flavor>.json`.
enum DemoMode {
  /// Real API only. Errors reach the screens. This is the default.
  off,

  /// Try the real API with a short timeout; if it is slow or fails, serve
  /// the simulated sample data instead.
  fallback,

  /// Never call the API; every response is simulated. For a phone with no
  /// network or when the backend is down for good.
  offline;

  bool get isEnabled => this != DemoMode.off;

  /// Parses the `DEMO_MODE` value. Unknown or empty values mean [off].
  static DemoMode parse(String raw) {
    final value = raw.trim().toLowerCase();
    for (final mode in DemoMode.values) {
      if (mode.name == value) {
        return mode;
      }
    }
    return DemoMode.off;
  }
}

/// Where a response came from. Screens never need this; it exists so the
/// demo banner and logs can tell live data from simulated data.
enum DataSource { live, simulated }
