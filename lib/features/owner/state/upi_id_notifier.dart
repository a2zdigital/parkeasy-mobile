import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/owner/data/models/owner_upi_id.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final upiIdProvider =
    AsyncNotifierProvider.autoDispose<UpiIdNotifier, UpiIdState>(
      UpiIdNotifier.new,
    );

/// What the owner is waiting on.
enum UpiIdAction { saving, verifying, removing, askingStaff }

class UpiIdState {
  const UpiIdState({this.upiId, this.busy, this.failure});

  /// The UPI ID on file; null when none was given.
  final OwnerUpiId? upiId;
  final UpiIdAction? busy;
  final ApiException? failure;

  bool get isBusy => busy != null;
}

/// The UPI ID the owner can be paid to. Saving or checking it asks the
/// API, which checks it live; the result is its status.
class UpiIdNotifier extends AutoDisposeAsyncNotifier<UpiIdState> {
  /// The format the API accepts, such as `name@bank`.
  static final RegExp format = RegExp(
    r'^[a-zA-Z0-9.\-_]{2,256}@[a-zA-Z]{2,64}$',
  );

  static bool isValid(String upiId) => format.hasMatch(upiId.trim());

  @override
  Future<UpiIdState> build() async =>
      UpiIdState(upiId: await ref.watch(ownerRepositoryProvider).upiId());

  /// True when the API saved the UPI ID, whatever the check found.
  Future<bool> save(String upiId) => _run(
    UpiIdAction.saving,
    (repository) => repository.saveUpiId(upiId.trim()),
  );

  /// True when the API checked the UPI ID again.
  Future<bool> verify() =>
      _run(UpiIdAction.verifying, (repository) => repository.verifyUpiId());

  /// Asks our team to check the UPI ID; true when the request was made.
  Future<bool> askStaff() => _run(
    UpiIdAction.askingStaff,
    (repository) => repository.requestUpiIdReview(),
  );

  /// True when the UPI ID is gone, including when the API had none.
  Future<bool> remove() => _run(UpiIdAction.removing, (repository) async {
    await repository.removeUpiId();
    return null;
  });

  Future<bool> _run(
    UpiIdAction action,
    Future<OwnerUpiId?> Function(OwnerRepository repository) call,
  ) async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return false;

    state = AsyncData(UpiIdState(upiId: current.upiId, busy: action));
    try {
      final upiId = await call(ref.read(ownerRepositoryProvider));
      state = AsyncData(UpiIdState(upiId: upiId));
      return true;
    } on ApiException catch (failure) {
      // The API has none: say so by showing none.
      if (failure.code == ApiErrorCode.upiIdNotFound) {
        state = AsyncData(
          UpiIdState(failure: action == UpiIdAction.removing ? null : failure),
        );
        return action == UpiIdAction.removing;
      }
      state = AsyncData(UpiIdState(upiId: current.upiId, failure: failure));
      return false;
    }
  }
}
