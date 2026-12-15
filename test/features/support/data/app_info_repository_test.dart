import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/support/data/app_info_repository.dart';
import 'package:app/features/support/data/models/app_info.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';

Map<String, dynamic> appInfoJson({
  String? email = 'help@example.test',
  String? phone = '+919000000009',
  String? privacy = 'https://example.test/privacy',
}) => {
  'data': {
    'name': 'Server name',
    'support': {'email': email, 'phone': phone},
    'links': {
      'privacy_policy': privacy,
      'terms_conditions': 'https://example.test/terms',
      'account_deletion': 'https://example.test/delete',
    },
  },
};

Map<String, dynamic> legalJson({
  String kind = 'privacy_policy',
  String body = 'First paragraph.\nSame paragraph.\n\nSecond paragraph.',
  String? effectiveOn = '2026-12-01',
}) => {
  'data': {
    'id': '01JLEGAL0000000000000000001',
    'kind': kind,
    'version': 2,
    'title': 'Privacy policy',
    'body': body,
    'status': 'published',
    'effective_on': effectiveOn,
    'published_at': '2026-11-30T10:00:00Z',
    'created_at': '2026-11-29T10:00:00Z',
    'updated_at': '2026-11-30T10:00:00Z',
  },
};

void main() {
  late Harness harness;
  late ProviderContainer container;

  setUp(() {
    // Signed out: both calls are public.
    harness = Harness();
    container = harness.container();
    addTearDown(container.dispose);
  });

  AppInfoRepository repository() => container.read(appInfoRepositoryProvider);

  group('info', () {
    test(
      'asks GET /app/info without a token and reads contact and links',
      () async {
        harness.http.respondTo('/app/info', 200, appInfoJson());

        final info = await repository().info();

        expect(harness.http.last.method, 'GET');
        expect(harness.http.last.path, '/app/info');
        expect(harness.http.last.headers['Authorization'], isNull);
        expect(info.support.emailAddress, 'help@example.test');
        expect(info.support.phoneNumber, '+919000000009');
        expect(
          info.links.forKind(LegalKind.privacyPolicy),
          'https://example.test/privacy',
        );
        expect(
          info.links.forKind(LegalKind.termsConditions),
          'https://example.test/terms',
        );
        expect(info.links.accountDeletion, 'https://example.test/delete');
      },
    );

    test('reads missing and blank values as unknown', () async {
      harness.http.respondTo(
        '/app/info',
        200,
        appInfoJson(email: null, phone: '  ', privacy: ''),
      );

      final info = await repository().info();

      expect(info.support.emailAddress, isNull);
      expect(info.support.phoneNumber, isNull);
      expect(info.support.isEmpty, isTrue);
      expect(info.links.forKind(LegalKind.privacyPolicy), isNull);
    });

    test('survives a response without support or links', () async {
      harness.http.respondTo('/app/info', 200, {
        'data': {'name': 'Server name', 'something_new': true},
      });

      expect(await repository().info(), AppInfo.empty);
    });
  });

  group('legal', () {
    test('asks GET /legal/{kind} and reads the published document', () async {
      harness.http.respond(200, legalJson());

      final document = await repository().legal(LegalKind.privacyPolicy);

      expect(harness.http.last.path, '/legal/privacy_policy');
      expect(document.kind, LegalKind.privacyPolicy);
      expect(document.title, 'Privacy policy');
      expect(document.effectiveDate, DateTime.utc(2026, 12));
      expect(document.paragraphs, [
        'First paragraph.\nSame paragraph.',
        'Second paragraph.',
      ]);
    });

    test('asks for the terms by their own path', () async {
      harness.http.respond(200, legalJson(kind: 'terms_conditions'));

      final document = await repository().legal(LegalKind.termsConditions);

      expect(harness.http.last.path, '/legal/terms_conditions');
      expect(document.kind, LegalKind.termsConditions);
    });

    test('keeps a kind it does not know and a missing date', () async {
      harness.http.respond(200, legalJson(kind: 'cookies', effectiveOn: null));

      final document = await repository().legal(LegalKind.privacyPolicy);

      expect(document.kind, LegalKind.unknown);
      expect(document.effectiveDate, isNull);
    });

    test('maps "nothing published" to NOT_FOUND', () {
      harness.http.respond(404, {
        'error': {'code': 'NOT_FOUND', 'message': 'Not found.'},
      });

      expect(
        repository().legal(LegalKind.termsConditions),
        throwsA(
          isA<ApiException>().having(
            (e) => e.code,
            'code',
            ApiErrorCode.notFound,
          ),
        ),
      );
    });
  });
}
