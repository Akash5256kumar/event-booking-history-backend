import 'package:equatable/equatable.dart';

/// User-facing reason an operation failed. Never carries a raw exception.
///
/// [message] is the server's message when the API contract says it is
/// user-ready (validation), otherwise empty — the UI resolves a localized text
/// from the failure type / [code] via `failure.localized(l10n)`.
sealed class Failure extends Equatable {
  const Failure([this.message = '', this.code]);

  /// User-ready message or empty.
  final String message;

  /// Backend `error.code` (CONTRACTS §1.2) — blocs switch on this.
  final String? code;

  @override
  List<Object?> get props => [message, code];
}

/// No connectivity / timeout.
class NetworkFailure extends Failure {
  const NetworkFailure([super.message, super.code]);
}

/// 5xx / unexpected response / `UPSTREAM_ERROR`.
class ServerFailure extends Failure {
  const ServerFailure([super.message, super.code]);
}

/// 401 — token missing/expired (`UNAUTHENTICATED`) or `INVALID_CREDENTIALS`.
class UnauthorizedFailure extends Failure {
  const UnauthorizedFailure([super.message, super.code]);
}

/// 403 — `FORBIDDEN` or `EMAIL_NOT_VERIFIED`.
class ForbiddenFailure extends Failure {
  const ForbiddenFailure([super.message, super.code]);
}

/// 404 — missing **or not owned** (`NOT_FOUND`).
class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message, super.code]);
}

/// Other 4xx: 409 `CONFLICT`, 410 `CODE_EXPIRED`, 422 `VALIDATION_ERROR` /
/// `INVALID_CODE` / `INTEGRATION_NOT_CONFIGURED` / `UNSUPPORTED_FILE`,
/// 429 `RATE_LIMITED`.
class ValidationFailure extends Failure {
  const ValidationFailure(String message, {String? code, this.fieldErrors = const {}, this.retryAt})
    : super(message, code);

  /// First message per field (`{'email': 'The email has already been taken.'}`).
  final Map<String, String> fieldErrors;

  /// When a 429 may be retried (`Retry-After`).
  final DateTime? retryAt;

  /// First field error for [field], if any.
  String? errorFor(String field) => fieldErrors[field];

  @override
  List<Object?> get props => [message, code, fieldErrors, retryAt];
}

/// Local storage read/write failed.
class CacheFailure extends Failure {
  const CacheFailure([super.message, super.code]);
}
