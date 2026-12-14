import 'exceptions.dart';
import 'failure.dart';

/// Converts any data-layer error into a [Failure] (guide §5.3).
///
/// Validation (422/409/410/429) keeps the server's user-ready message (first
/// field error when present) and the field map; other failures carry only the
/// code so the UI can pick a localized message.
Failure mapExceptionToFailure(Object error, {String clientErrorFallback = ''}) => switch (error) {
  NetworkException() => const NetworkFailure(),
  CacheException() => const CacheFailure(),
  ApiException(statusCode: 401, :final code) => UnauthorizedFailure('', code),
  ApiException(statusCode: 403, :final code) => ForbiddenFailure('', code),
  ApiException(statusCode: 404, :final code) => NotFoundFailure('', code),
  ApiException(isClientError: true) => ValidationFailure(
    error.firstMessage ?? clientErrorFallback,
    code: error.code,
    fieldErrors: error.fieldErrors,
    retryAt: error.retryAt,
  ),
  ApiException(:final code) => ServerFailure('', code),
  _ => const ServerFailure(),
};
