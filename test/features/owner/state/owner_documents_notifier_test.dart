import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/state/owner_documents_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  late Harness harness;
  late ProviderContainer container;

  OwnerDocumentsNotifier notifier() =>
      container.read(ownerDocumentsProvider.notifier);

  setUp(() async {
    harness = Harness(token: validToken());
    container = harness.container();
    addTearDown(container.dispose);
    container.listen(ownerDocumentsProvider, (_, _) {});
    await container.read(ownerDocumentsProvider.future);
  });

  group("the picker's cached copy of an uploaded file", () {
    test('is deleted after a successful upload', () async {
      harness.http.respond(201, {
        'data': {
          'id': 'd1',
          'type': 'identity',
          'file_name': 'pan.jpg',
          'mime_type': 'image/jpeg',
          'size_bytes': 2048,
          'url': 'https://files.test/d1',
          'created_at': '2026-11-02T04:00:00Z',
          'document_number': 'ABCPE1234F',
          'is_expired': false,
        },
      });

      final saved = await notifier().upload(
        OwnerDocumentType.identity,
        pickedFile('pan.jpg'),
        documentNumber: 'ABCPE1234F',
        identityKind: 'pan',
      );

      expect(saved, isTrue);
      expect(harness.files.cleared, 1);
    });

    test('is deleted after a failed upload', () async {
      harness.http.fail(DioExceptionType.connectionError);

      final saved = await notifier().upload(
        OwnerDocumentType.identity,
        pickedFile('pan.jpg'),
      );

      expect(saved, isFalse);
      expect(
        container.read(ownerDocumentsProvider).valueOrNull?.failure?.code,
        ApiErrorCode.network,
      );
      expect(harness.files.cleared, 1);
    });

    test('is deleted when the file is too large to send', () async {
      final saved = await notifier().upload(
        OwnerDocumentType.identity,
        pickedFile('pan.jpg', sizeBytes: 6 * 1024 * 1024),
      );

      expect(saved, isFalse);
      expect(harness.http.requests.where((r) => r.method == 'POST'), isEmpty);
      expect(harness.files.cleared, 1);
    });
  });
}
