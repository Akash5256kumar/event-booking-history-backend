/// Backend error codes (CONTRACTS §1.2). Blocs switch on these.
abstract final class ErrorCodes {
  static const String unauthenticated = 'UNAUTHENTICATED';
  static const String invalidCredentials = 'INVALID_CREDENTIALS';
  static const String forbidden = 'FORBIDDEN';
  static const String emailNotVerified = 'EMAIL_NOT_VERIFIED';
  static const String notFound = 'NOT_FOUND';
  static const String conflict = 'CONFLICT';
  static const String codeExpired = 'CODE_EXPIRED';
  static const String validation = 'VALIDATION_ERROR';
  static const String invalidCode = 'INVALID_CODE';
  static const String integrationNotConfigured = 'INTEGRATION_NOT_CONFIGURED';
  static const String unsupportedFile = 'UNSUPPORTED_FILE';
  static const String rateLimited = 'RATE_LIMITED';
  static const String upstream = 'UPSTREAM_ERROR';
  static const String server = 'SERVER_ERROR';
}
