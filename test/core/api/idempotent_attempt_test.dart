import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/idempotent_attempt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int made;
  late List<Duration> waits;
  late IdempotentAttempt attempt;

  setUp(() {
    made = 0;
    waits = [];
    attempt = IdempotentAttempt(
      newKey: () => 'key-${++made}',
      wait: (delay) async => waits.add(delay),
    );
  });

  /// Sends through [attempt], answering with [answers] in order, and
  /// returns the keys it was sent with.
  Future<List<String>> send(List<Object> answers) async {
    final keys = <String>[];
    try {
      await attempt.run((key) async {
        keys.add(key);
        final answer = answers.removeAt(0);
        if (answer is ApiErrorCode) throw ApiException(code: answer);
        return answer;
      });
    } on ApiException {
      // The keys are what is checked.
    }
    return keys;
  }

  test('a lost answer keeps the key for the retry', () async {
    expect(await send([ApiErrorCode.network]), ['key-1']);
    expect(await send(['done']), ['key-1']);
    expect(await send(['done']), ['key-2']);
  });

  test('a definite refusal starts a new attempt', () async {
    expect(await send([ApiErrorCode.validationFailed]), ['key-1']);
    expect(await send(['done']), ['key-2']);
  });

  test('a check in progress is sent again once, after 5 s, same key', () async {
    expect(await send([ApiErrorCode.providerCheckInProgress, 'done']), [
      'key-1',
      'key-1',
    ]);
    expect(waits, [const Duration(seconds: 5)]);
  });

  test('still in progress is not retried again, and keeps the key', () async {
    expect(
      await send([
        ApiErrorCode.providerCheckInProgress,
        ApiErrorCode.providerCheckInProgress,
      ]),
      ['key-1', 'key-1'],
    );
    expect(waits, hasLength(1));
    expect(await send(['done']), ['key-1']);
  });

  test('reset starts a new attempt', () async {
    await send([ApiErrorCode.network]);
    attempt.reset();
    expect(await send(['done']), ['key-2']);
  });
}
