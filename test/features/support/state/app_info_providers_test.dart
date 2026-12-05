import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/support/data/models/app_info.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:app/features/support/state/app_info_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';
import '../data/app_info_repository_test.dart' show appInfoJson, legalJson;

void main() {
  late Harness harness;
  late ProviderContainer container;

  setUp(() {
    harness = Harness();
    container = harness.container();
    addTearDown(container.dispose);
  });

  int infoRequests() =>
      harness.http.requests.where((r) => r.path == '/app/info').length;

  group('appInfoProvider', () {
    test('loads once and keeps the answer for the session', () async {
      harness.http.respondTo('/app/info', 200, appInfoJson());

      final first = await container.read(appInfoProvider.future);
      // Nobody listens any more; a kept answer is not asked for again.
      await Future<void>.delayed(Duration.zero);
      final again = await container.read(appInfoProvider.future);

      expect(first.support.emailAddress, 'help@example.test');
      expect(again, first);
      expect(infoRequests(), 1);
    });

    test('a failure is "nothing known", never an error', () async {
      harness.http.respondTo('/app/info', 500, {
        'error': {'code': 'INTERNAL_ERROR', 'message': 'Oops.'},
      });

      expect(await container.read(appInfoProvider.future), AppInfo.empty);
    });

    test('a network failure is not kept: the next reader asks again', () async {
      harness.http.failFor('/app/info', DioExceptionType.connectionError);
      final subscription = container.listen(appInfoProvider, (_, _) {});
      expect(await container.read(appInfoProvider.future), AppInfo.empty);
      subscription.close();
      await Future<void>.delayed(Duration.zero);

      harness.http.respondTo('/app/info', 200, appInfoJson());
      final info = await container.read(appInfoProvider.future);

      expect(info.support.phoneNumber, '+919000000009');
      expect(infoRequests(), 2);
    });
  });

  group('legalDocumentProvider', () {
    test('gives the published document', () async {
      harness.http.respond(200, legalJson());

      final document = await container.read(
        legalDocumentProvider(LegalKind.privacyPolicy).future,
      );

      expect(document?.title, 'Privacy policy');
    });

    test('gives null while nothing is published', () async {
      harness.http.respond(404, {
        'error': {'code': 'NOT_FOUND', 'message': 'Not found.'},
      });

      expect(
        await container.read(
          legalDocumentProvider(LegalKind.termsConditions).future,
        ),
        isNull,
      );
    });

    test('any other failure is an error, and a retry asks again', () async {
      harness.http.fail(DioExceptionType.connectionError);
      final provider = legalDocumentProvider(LegalKind.privacyPolicy);
      final subscription = container.listen(provider, (_, _) {});

      await expectLater(
        container.read(provider.future),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.network,
          ),
        ),
      );

      harness.http.respond(200, legalJson());
      container.invalidate(provider);
      final document = await container.read(provider.future);

      expect(document?.title, 'Privacy policy');
      subscription.close();
    });
  });
}
