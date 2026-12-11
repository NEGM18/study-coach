import 'package:study_coach/core/network/api_exception.dart';
import 'package:study_coach/l10n/generated/app_localizations.dart';

String localizeApiError(Object error, AppLocalizations l10n) {
  if (error is ApiException) {
    return switch (error.kind) {
      ApiErrorKind.network => l10n.coreErrorNetwork,
      ApiErrorKind.unauthorized => l10n.coreErrorUnauthorized,
      ApiErrorKind.forbidden => l10n.coreErrorForbidden,
      ApiErrorKind.notFound => l10n.coreErrorNotFound,
      ApiErrorKind.conflict => l10n.coreErrorConflict,
      ApiErrorKind.payloadTooLarge => l10n.coreErrorPayloadTooLarge,
      ApiErrorKind.unsupportedMediaType => l10n.coreErrorUnsupportedMedia,
      ApiErrorKind.validation => l10n.coreErrorValidation,
      ApiErrorKind.server => l10n.coreErrorServer,
      ApiErrorKind.unknown => l10n.coreErrorUnknown,
    };
  }
  return l10n.coreErrorUnknown;
}
