/// The signed-in account, as the app needs it.
class AuthUser {
  const new({required this.id, required this.email, required this.name});

  final String id;
  final String email;

  /// The name given at sign-up; empty when none was stored.
  final String name;
}

/// What a sign-up or sign-in produced.
enum AuthOutcome {
  /// The account exists and the user is signed in.
  signedIn,

  /// The account exists but Supabase wants the email confirmed first.
  needsEmailConfirmation,

  /// DEMO MODE: Supabase was unreachable, so the user was signed in on this
  /// device only. Nothing was saved to the server.
  signedInOnDevice,
}

/// Why an auth call failed, in terms the screens can show.
enum AuthFailureKind {
  invalidCredentials,
  emailTaken,
  emailNotConfirmed,
  weakPassword,
  rateLimited,
  network,
  unknown,
}

class AuthFailure implements Exception {
  const new(this.kind, [this.detail = '']);

  final AuthFailureKind kind;

  /// The backend's own message, for logs only.
  final String detail;

  @override
  String toString() => 'AuthFailure($kind${detail.isEmpty ? '' : ': $detail'})';
}
