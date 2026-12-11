enum EmailValidationIssue { empty, invalidFormat }

enum PasswordValidationIssue { tooShort }

abstract final class AuthValidators {
  static const int minPasswordLength = 8;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static EmailValidationIssue? validateEmail(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) {
      return EmailValidationIssue.empty;
    }
    if (!_emailPattern.hasMatch(trimmed)) {
      return EmailValidationIssue.invalidFormat;
    }
    return null;
  }

  static PasswordValidationIssue? validatePassword(String? raw) {
    final value = raw ?? '';
    if (value.length < minPasswordLength) {
      return PasswordValidationIssue.tooShort;
    }
    return null;
  }
}
