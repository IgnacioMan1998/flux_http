import 'flux_adapter.dart';

/// Represents a failed HTTP request.
///
/// Either:
/// - A network-level failure (no HTTP response) — [errorType] is set, [statusCode] is null.
/// - An HTTP error response — [statusCode] is set (4xx/5xx), [errorType] is null.
/// - A successful response that could not be converted — [isParseError] is true.
///
/// When produced via [FluxApiBase.resolveFailure], [resolvedMessage] is
/// pre-populated with a human-readable string — no need to call
/// `client.toMessage(failure)` at every call site.
class FluxFailure {
  const FluxFailure({
    this.statusCode,
    this.exception,
    this.data,
    this.errorType,
    this.resolvedMessage,
    this.isParseError = false,
    this.stackTrace,
  });

  /// HTTP status code returned by the server (4xx/5xx), if any.
  final int? statusCode;

  /// The original low-level exception (e.g. [SocketException]).
  final Object? exception;

  /// Raw response body from the server, if any.
  final Object? data;

  /// Set when the failure is a network-level error (no HTTP response received).
  /// `null` means the server responded with a non-2xx status code.
  final FluxAdapterErrorType? errorType;

  /// Human-readable message, stamped by [FluxApiBase.resolveFailure].
  ///
  /// `null` when the failure was not processed through [FluxApiBase] — call
  /// `client.toMessage(this)` in that case.
  final String? resolvedMessage;

  /// `true` when the server answered correctly but `onSuccess` / `fromJson`
  /// threw. The original error is in [exception] and the body in [data].
  final bool isParseError;

  /// Where [exception] was thrown, when [isParseError] is `true`.
  final StackTrace? stackTrace;

  /// Returns `true` when the failure occurred before any HTTP response arrived.
  bool get isNetworkError => errorType != null;

  FluxFailure copyWith({
    int? statusCode,
    Object? exception,
    Object? data,
    FluxAdapterErrorType? errorType,
    String? resolvedMessage,
    bool? isParseError,
    StackTrace? stackTrace,
  }) =>
      FluxFailure(
        statusCode: statusCode ?? this.statusCode,
        exception: exception ?? this.exception,
        data: data ?? this.data,
        errorType: errorType ?? this.errorType,
        resolvedMessage: resolvedMessage ?? this.resolvedMessage,
        isParseError: isParseError ?? this.isParseError,
        stackTrace: stackTrace ?? this.stackTrace,
      );

  @override
  String toString() => isParseError
      ? 'FluxFailure(parse error: $exception, data: $data)'
      : 'FluxFailure(statusCode: $statusCode, errorType: $errorType, data: $data)';
}
