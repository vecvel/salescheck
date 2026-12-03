/// What went wrong talking to a provider, in terms the app can show.
enum AiErrorKind {
  /// Missing, wrong or revoked API key (401/403).
  auth,

  /// Too many requests or out of credit/quota (429, some 402/403).
  rateLimit,

  /// The model name doesn't exist for this provider (404 on the model).
  model,

  /// No connection, DNS failure or timeout.
  network,

  /// The provider answered, but not in a shape we understand.
  badResponse,

  /// Any other provider error (5xx, 400 with a message).
  provider,
}

class AiException implements Exception {
  final AiErrorKind kind;
  final String message;
  final int? statusCode;

  /// The machine-readable code from the error body, when the provider sends
  /// one (`{"error":{"code":"rate_limit_exceeded"}}`).
  final String? code;

  /// How long until the server will accept requests again, from the
  /// `Retry-After` header.
  final Duration? retryAfter;

  const AiException(
    this.kind,
    this.message, {
    this.statusCode,
    this.code,
    this.retryAfter,
  });

  @override
  String toString() => 'AiException($kind, $statusCode): $message';
}
