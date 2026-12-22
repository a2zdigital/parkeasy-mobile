import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';

/// One idempotency key per attempt at a write the API must not repeat,
/// such as a paid provider check.
///
/// The key is reused while the answer is unknown (a lost connection, a
/// busy server, `PROVIDER_CHECK_IN_PROGRESS`), so a retry cannot run the
/// check twice. A definite answer, success or refusal, ends the attempt
/// and the next one gets a new key.
///
/// `PROVIDER_CHECK_IN_PROGRESS` is retried once, after
/// [inProgressRetryDelay], with the same key: the first request is usually
/// finished by then.
class IdempotentAttempt {
  IdempotentAttempt({
    required String Function() newKey,
    required Future<void> Function(Duration) wait,
  }) : _newKey = newKey,
       _wait = wait;

  static const Duration inProgressRetryDelay = Duration(seconds: 5);

  final String Function() _newKey;
  final Future<void> Function(Duration) _wait;
  String? _key;

  /// Whether [failure] leaves the attempt open, so the key is kept.
  static bool keepsKey(ApiException failure) =>
      failure.isTransient ||
      failure.code == ApiErrorCode.providerCheckInProgress;

  /// Sends [request] with this attempt's key.
  Future<T> run<T>(Future<T> Function(String key) request) async {
    final key = _key ??= _newKey();
    try {
      T result;
      try {
        result = await request(key);
      } on ApiException catch (failure) {
        if (failure.code != ApiErrorCode.providerCheckInProgress) rethrow;
        await _wait(inProgressRetryDelay);
        result = await request(key);
      }
      _key = null;
      return result;
    } on ApiException catch (failure) {
      if (!keepsKey(failure)) _key = null;
      rethrow;
    }
  }

  /// Ends the attempt: the next request is a new one.
  void reset() => _key = null;
}
