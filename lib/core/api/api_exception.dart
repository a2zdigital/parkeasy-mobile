import 'package:app/core/api/api_error_code.dart';

/// The one failure type the rest of the app sees from the API layer.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    this.message,
    this.status,
    this.requestId,
    this.fieldErrors = const {},
    this.retryAfter,
    this.details,
  });

  /// Builds the exception from an error response body. Tolerates a body
  /// that is not the documented envelope (a proxy's HTML error page, for
  /// example) by reporting [ApiErrorCode.unknown].
  factory ApiException.fromResponse(
    Object? body, {
    int? status,
    Duration? retryAfter,
  }) {
    final error = body is Map ? body['error'] : null;
    if (error is! Map) {
      return ApiException(
        code: ApiErrorCode.unknown,
        status: status,
        retryAfter: retryAfter,
      );
    }

    final details = error['details'];
    final fieldErrors = <String, List<String>>{};
    if (details is Map) {
      details.forEach((key, value) {
        if (key is String && value is List) {
          fieldErrors[key] = value.whereType<String>().toList();
        }
      });
    }

    final message = error['message'];
    final requestId = error['request_id'];

    return ApiException(
      code: ApiErrorCode.fromWire(error['code']),
      message: message is String ? message : null,
      status: status,
      requestId: requestId is String ? requestId : null,
      fieldErrors: fieldErrors,
      retryAfter: retryAfter,
      details: details is Map ? Map<String, dynamic>.from(details) : null,
    );
  }

  final ApiErrorCode code;

  /// The API's English message. A fallback for display only; screens use
  /// their own text for the codes they handle.
  final String? message;

  final int? status;

  /// Shown on error screens so support can find the request.
  final String? requestId;

  /// Field name to messages, present on `VALIDATION_FAILED`.
  final Map<String, List<String>> fieldErrors;

  /// From the `Retry-After` header on `RATE_LIMITED`.
  final Duration? retryAfter;

  /// The error's `details` object as sent, for codes that carry more than
  /// field errors: `size_classes` on `VEHICLE_SIZE_REQUIRED`, `bookings` on
  /// `VEHICLE_HAS_SEVERAL_BOOKINGS`. Null when there was none.
  final Map<String, dynamic>? details;

  /// True when repeating the same request later can succeed.
  /// `PAYMENT_PROVIDER_UNAVAILABLE` is the payment provider not answering
  /// for a moment; the API asks for a retry with the same key.
  bool get isTransient => switch (code) {
    ApiErrorCode.network ||
    ApiErrorCode.paymentProviderUnavailable ||
    ApiErrorCode.rcCheckUnavailable ||
    ApiErrorCode.pincodeLookupUnavailable ||
    ApiErrorCode.timeout ||
    ApiErrorCode.serviceUnavailable ||
    ApiErrorCode.internalError ||
    ApiErrorCode.rateLimited ||
    ApiErrorCode.requestInProgress => true,
    _ => false,
  };

  @override
  String toString() =>
      'ApiException(${code.name}, status: $status, requestId: $requestId)';
}
