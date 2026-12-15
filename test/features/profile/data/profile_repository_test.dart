import 'dart:convert';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late Harness harness;
  late ProviderContainer container;

  setUp(() {
    harness = Harness(token: validToken());
    container = harness.container();
    addTearDown(container.dispose);
  });

  ProfileRepository repository() => container.read(profileRepositoryProvider);

  Map<String, dynamic> sentBody() {
    final data = harness.http.last.data;
    return data is String
        ? jsonDecode(data) as Map<String, dynamic>
        : Map<String, dynamic>.from(data as Map);
  }

  group('closeAccount', () {
    test('sends DELETE /me with the reason, signed in', () async {
      harness.http.respond(204, '');

      await repository().closeAccount(reason: 'Moving city');

      expect(harness.http.last.method, 'DELETE');
      expect(harness.http.last.path, '/me');
      expect(harness.http.last.headers['Authorization'], 'Bearer token-1');
      expect(sentBody(), {'reason': 'Moving city'});
    });

    test('sends no reason when none was given', () async {
      harness.http.respond(204, '');

      await repository().closeAccount();

      expect(sentBody(), isEmpty);
    });

    test('maps a refusal to ACCOUNT_CLOSURE_NOT_ALLOWED with its message', () {
      harness.http.respond(409, {
        'error': {
          'code': 'ACCOUNT_CLOSURE_NOT_ALLOWED',
          'message': 'You have a booking that has not ended yet.',
        },
      });

      expect(
        repository().closeAccount(),
        throwsA(
          isA<ApiException>()
              .having(
                (e) => e.code,
                'code',
                ApiErrorCode.accountClosureNotAllowed,
              )
              .having(
                (e) => e.message,
                'message',
                'You have a booking that has not ended yet.',
              ),
        ),
      );
    });
  });
}
