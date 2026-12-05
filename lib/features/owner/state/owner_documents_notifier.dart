import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ownerFacilityChoicesProvider =
    FutureProvider.autoDispose<List<OwnerParkingLot>>((ref) async {
      final repository = ref.watch(ownerRepositoryProvider);
      final facilities = <OwnerParkingLot>[];
      String? cursor;

      while (true) {
        final page = await repository.facilities(cursor: cursor);
        facilities.addAll(page.items);
        if (!page.hasMore) return facilities;
        cursor = page.nextCursor;
        if (cursor == null) {
          throw StateError('A facility page with more results needs a cursor.');
        }
      }
    });

final ownerDocumentsProvider =
    AsyncNotifierProvider.autoDispose<
      OwnerDocumentsNotifier,
      OwnerDocumentsState
    >(OwnerDocumentsNotifier.new);

class OwnerDocumentsState {
  const OwnerDocumentsState({
    required this.documents,
    this.identity = const IdentityRequirements(),
    this.isBusy = false,
    this.failure,
    this.problem,
  });

  final List<OwnerDocument> documents;

  /// What the identity service needs: the PAN's date of birth.
  final IdentityRequirements identity;
  final bool isBusy;
  final ApiException? failure;

  /// Why the chosen file was not sent; the API never saw it.
  final PickProblem? problem;
}

/// The documents sent with the owner application. Each change re-reads the
/// list, so the links are always fresh.
class OwnerDocumentsNotifier
    extends AutoDisposeAsyncNotifier<OwnerDocumentsState> {
  @override
  Future<OwnerDocumentsState> build() async {
    final list = await ref.watch(ownerRepositoryProvider).documentList();
    return OwnerDocumentsState(
      documents: list.documents,
      identity: list.identity,
    );
  }

  /// Reads the list again, e.g. after a DigiLocker check of the Aadhaar.
  Future<void> reload() async {
    final current = state.valueOrNull;
    try {
      final list = await ref.read(ownerRepositoryProvider).documentList();
      state = AsyncData(
        OwnerDocumentsState(documents: list.documents, identity: list.identity),
      );
    } on Object {
      if (current != null) state = AsyncData(current);
    }
  }

  /// Returns whether the document was saved. Afterwards, saved or not, the
  /// picker's copy of the file is deleted from the app's cache.
  ///
  /// Without a [file], only a PAN can be sent: by its number alone.
  Future<bool> upload(
    OwnerDocumentType type,
    PickedFile? file, {
    String? expiresOn,
    String? parkingLotId,
    String? documentNumber,
    String? identityKind,
    String? dateOfBirth,
    String? nameOnPan,
  }) async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return false;
    final picker = ref.read(filePickerServiceProvider);
    try {
      return await _upload(
        current,
        type,
        file,
        expiresOn: expiresOn,
        parkingLotId: parkingLotId,
        documentNumber: documentNumber,
        identityKind: identityKind,
        dateOfBirth: dateOfBirth,
        nameOnPan: nameOnPan,
      );
    } finally {
      await picker.clearTemporaryFiles();
    }
  }

  Future<bool> _upload(
    OwnerDocumentsState current,
    OwnerDocumentType type,
    PickedFile? file, {
    String? expiresOn,
    String? parkingLotId,
    String? documentNumber,
    String? identityKind,
    String? dateOfBirth,
    String? nameOnPan,
  }) async {
    if (file == null) {
      if (type != OwnerDocumentType.identity ||
          identityKind != 'pan' ||
          documentNumber == null) {
        return false;
      }
      return _run(current, () async {
        await ref
            .read(ownerRepositoryProvider)
            .addPanNumber(
              documentNumber,
              dateOfBirth: dateOfBirth,
              nameOnPan: nameOnPan,
            );
      });
    }
    if (file.sizeBytes > maxUploadBytes) {
      state = AsyncData(
        OwnerDocumentsState(
          documents: current.documents,
          identity: current.identity,
          problem: PickProblem.tooLarge,
        ),
      );
      return false;
    }

    return _run(current, () async {
      await ref
          .read(ownerRepositoryProvider)
          .uploadDocument(
            type,
            file,
            expiresOn: expiresOn,
            parkingLotId: parkingLotId,
            documentNumber: documentNumber,
            identityKind: identityKind,
            dateOfBirth: dateOfBirth,
            nameOnPan: nameOnPan,
          );
    });
  }

  /// The picker could not give a usable file; nothing was sent.
  void pickFailed(PickProblem problem) {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return;
    state = AsyncData(
      OwnerDocumentsState(
        documents: current.documents,
        identity: current.identity,
        problem: problem,
      ),
    );
  }

  Future<void> remove(OwnerDocument document) async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return;
    await _run(current, () async {
      await ref.read(ownerRepositoryProvider).deleteDocument(document.id);
    });
  }

  Future<bool> _run(
    OwnerDocumentsState current,
    Future<void> Function() change,
  ) async {
    state = AsyncData(
      OwnerDocumentsState(
        documents: current.documents,
        identity: current.identity,
        isBusy: true,
      ),
    );
    try {
      await change();
      final list = await ref.read(ownerRepositoryProvider).documentList();
      state = AsyncData(
        OwnerDocumentsState(documents: list.documents, identity: list.identity),
      );
      return true;
    } on ApiException catch (failure) {
      state = AsyncData(
        OwnerDocumentsState(
          documents: current.documents,
          identity: current.identity,
          failure: failure,
        ),
      );
      return false;
    } on Object {
      state = AsyncData(
        OwnerDocumentsState(
          documents: current.documents,
          identity: current.identity,
          failure: const ApiException(code: ApiErrorCode.unknown),
        ),
      );
      return false;
    }
  }
}
