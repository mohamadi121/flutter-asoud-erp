enum ApiFailureKind {
  invalidCredentials,
  unauthenticated,
  validation,
  forbidden,
  conflict,
  rateLimited,
  timeout,
  network,
  server,
  protocol,
  cancelled,
  responseTooLarge,
}

class ApiException implements Exception {
  const ApiException({
    required this.kind,
    required this.message,
    this.statusCode,
    this.code,
  });

  const ApiException.protocol()
      : kind = ApiFailureKind.protocol,
        message = 'پاسخ سرور قابل پردازش نیست. لطفاً با پشتیبانی تماس بگیرید.',
        statusCode = null,
        code = null;

  final String message;
  final int? statusCode;
  final ApiFailureKind kind;

  /// A machine-readable code from a validated envelope, a server validation
  /// entry (HTTP 417), or an app-level cancellation such as a context change.
  final String? code;

  bool get isUnauthorized => kind == ApiFailureKind.unauthenticated;

  @override
  String toString() => 'ApiException($kind, $statusCode)';
}
