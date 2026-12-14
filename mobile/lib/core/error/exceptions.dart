/// Data-layer exceptions. Repositories convert them with `mapExceptionToFailure`;
/// they never reach blocs or widgets.
library;

/// No connectivity, DNS failure or timeout.
class NetworkException implements Exception {
  /// Creates the exception.
  const NetworkException([this.reason]);

  /// Debug-only reason (never shown to users).
  final String? reason;

  @override
  String toString() => 'NetworkException(${reason ?? ''})';
}

/// Non-success API response (CONTRACTS §1.1 error envelope).
class ApiException implements Exception {
  /// Creates the exception.
  const ApiException({this.statusCode, this.code, this.message, this.details = const {}, this.retryAt});

  /// HTTP status.
  final int? statusCode;

  /// `error.code` (e.g. `VALIDATION_ERROR`).
  final String? code;

  /// Envelope `message`.
  final String? message;

  /// `error.details`: field → messages (validation).
  final Map<String, List<String>> details;

  /// Parsed `Retry-After` for 429.
  final DateTime? retryAt;

  /// 4xx.
  bool get isClientError => statusCode != null && statusCode! >= 400 && statusCode! < 500;

  /// First message per field.
  Map<String, String> get fieldErrors => {
    for (final e in details.entries)
      if (e.value.isNotEmpty) e.key: e.value.first,
  };

  /// First validation message of any field, else [message].
  String? get firstMessage => fieldErrors.values.isNotEmpty ? fieldErrors.values.first : message;

  @override
  String toString() => 'ApiException($statusCode, $code, $message)';
}

/// Local cache read/write failed.
class CacheException implements Exception {
  /// Creates the exception.
  const CacheException([this.reason]);

  /// Debug-only reason.
  final String? reason;

  @override
  String toString() => 'CacheException(${reason ?? ''})';
}
