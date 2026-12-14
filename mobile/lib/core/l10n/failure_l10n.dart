import '../error/error_codes.dart';
import '../error/failure.dart';
import '../../l10n/gen/app_localizations.dart';

/// Resolves a user-facing message for a [Failure] (guide §5.3: users never see
/// raw server text unless the contract says it is user-ready — validation is).
extension FailureL10n on Failure {
  /// Localized message.
  String localized(AppLocalizations l10n) => switch (this) {
    NetworkFailure() => l10n.coreErrorNetwork,
    CacheFailure() => l10n.coreErrorCache,
    UnauthorizedFailure(code: ErrorCodes.invalidCredentials) => l10n.coreErrorInvalidCredentials,
    UnauthorizedFailure() => l10n.coreErrorUnauthorized,
    ForbiddenFailure(code: ErrorCodes.emailNotVerified) => l10n.coreErrorEmailNotVerified,
    ForbiddenFailure() => l10n.coreErrorForbidden,
    NotFoundFailure() => l10n.coreErrorNotFound,
    ServerFailure(code: ErrorCodes.upstream) => l10n.coreErrorUpstream,
    ServerFailure() => l10n.coreErrorServer,
    ValidationFailure() => _validation(this as ValidationFailure, l10n),
  };

  static String _validation(ValidationFailure f, AppLocalizations l10n) => switch (f.code) {
    ErrorCodes.codeExpired => l10n.coreErrorCodeExpired,
    ErrorCodes.invalidCode => l10n.coreErrorInvalidCode,
    ErrorCodes.integrationNotConfigured => l10n.coreErrorIntegrationNotConfigured,
    ErrorCodes.unsupportedFile => l10n.coreErrorUnsupportedFile,
    ErrorCodes.rateLimited => l10n.coreErrorRateLimited,
    ErrorCodes.conflict when f.message.isEmpty => l10n.coreErrorConflict,
    // VALIDATION_ERROR: Laravel field messages are user-ready (CONTRACTS §1.1).
    _ => f.message.isNotEmpty ? f.message : l10n.coreErrorGeneric,
  };
}
