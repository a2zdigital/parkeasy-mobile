import 'dart:async';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/profile/state/close_account_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late Harness harness;
  late ProviderContainer container;

  CloseAccountState state() => container.read(closeAccountProvider);
  CloseAccountNotifier notifier() =>
      container.read(closeAccountProvider.notifier);

  setUp(() async {
    harness = Harness(token: validToken());
    container = harness.container();
    addTearDown(container.dispose);
    container
      ..listen(sessionControllerProvider, (_, _) {})
      ..listen(closeAccountProvider, (_, _) {});
    harness.http.respond(200, {'data': userJson()});
    await container.read(sessionControllerProvider.notifier).restore();
  });

  const refusal = {
    'error': {
      'code': 'ACCOUNT_CLOSURE_NOT_ALLOWED',
      'message': 'You have a booking that has not ended yet.',
    },
  };

  test('closes the account and ends the session on this device', () async {
    final tasks = <bool>[];
    container
        .read(beforeSignOutProvider)
        .add(({required accountClosed}) async => tasks.add(accountClosed));
    harness.http.respond(204, '');

    final closed = await notifier().close(reason: '  Moving city  ');

    expect(closed, isTrue);
    expect(harness.http.last.path, '/me');
    expect(harness.http.last.method, 'DELETE');
    expect(harness.http.lastBody, {'reason': 'Moving city'});
    // Signed out exactly as sign-out does, without a logout request.
    expect(tasks, [true]);
    expect(harness.tokens.token, isNull);
    expect(container.read(sessionControllerProvider), isA<SignedOut>());
    expect(
      harness.http.requests.where((r) => r.path == '/auth/logout'),
      isEmpty,
    );
  });

  test('sends no reason when the field was left blank', () async {
    harness.http.respond(204, '');

    await notifier().close(reason: '   ');

    expect(harness.http.lastBody, isEmpty);
  });

  test('a refusal shows the API reason and stays signed in', () async {
    harness.http.respond(409, refusal);

    final closed = await notifier().close();

    expect(closed, isFalse);
    expect(state().refusal, 'You have a booking that has not ended yet.');
    expect(state().failure, isNull);
    expect(state().isSubmitting, isFalse);
    expect(harness.tokens.token, isNotNull);
    expect(container.read(sessionControllerProvider), isA<SignedIn>());
  });

  test('a refusal without a message is still a refusal', () async {
    harness.http.respond(409, {
      'error': {'code': 'ACCOUNT_CLOSURE_NOT_ALLOWED'},
    });

    await notifier().close();

    expect(state().refusal, isEmpty);
  });

  test('another failure is kept for the usual error text', () async {
    harness.http.fail(DioExceptionType.connectionError);

    final closed = await notifier().close();

    expect(closed, isFalse);
    expect(state().failure?.code, ApiErrorCode.network);
    expect(state().refusal, isNull);
    expect(harness.tokens.token, isNotNull);
  });

  test('can be tried again after a failure', () async {
    harness.http.fail(DioExceptionType.connectionError);
    await notifier().close();
    harness.http.respond(204, '');

    final closed = await notifier().close();

    expect(closed, isTrue);
    expect(harness.tokens.token, isNull);
  });

  test('ignores a second press while the first is running', () async {
    final release = Completer<void>();
    harness.http.respondLater(204, '', release: release);

    final first = notifier().close();
    await harness.http.waitForRequests(2);
    expect(state().isSubmitting, isTrue);
    expect(await notifier().close(), isFalse);

    release.complete();
    expect(await first, isTrue);
    expect(
      harness.http.requests.where(
        (r) => r.path == '/me' && r.method == 'DELETE',
      ),
      hasLength(1),
    );
  });
}
