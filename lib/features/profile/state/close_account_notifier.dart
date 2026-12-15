import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final closeAccountProvider =
    NotifierProvider.autoDispose<CloseAccountNotifier, CloseAccountState>(
      CloseAccountNotifier.new,
    );

/// The most characters the API accepts for the reason.
const closeAccountReasonMaxLength = 500;

class CloseAccountState {
  const CloseAccountState({
    this.isSubmitting = false,
    this.isClosed = false,
    this.refusal,
    this.failure,
  });

  final bool isSubmitting;

  /// The account is closed; the session is ending.
  final bool isClosed;

  /// `ACCOUNT_CLOSURE_NOT_ALLOWED`: the account stays open, for the reason
  /// the API gives (an open booking; an owner or staff account). Empty
  /// when the API gave no message.
  final String? refusal;

  /// Any other failure, for the app's usual error text.
  final ApiException? failure;
}

/// Closes the signed-in person's account. On success the session ends on
/// this device exactly as signing out does.
class CloseAccountNotifier extends AutoDisposeNotifier<CloseAccountState> {
  @override
  CloseAccountState build() => const CloseAccountState();

  /// Returns whether the account was closed.
  Future<bool> close({String? reason}) async {
    if (state.isSubmitting || state.isClosed) return false;
    final trimmed = reason?.trim();
    final repository = ref.read(profileRepositoryProvider);
    final session = ref.read(sessionControllerProvider.notifier);

    state = const CloseAccountState(isSubmitting: true);
    try {
      await repository.closeAccount(
        reason: trimmed == null || trimmed.isEmpty ? null : trimmed,
      );
    } on ApiException catch (failure) {
      state = failure.code == ApiErrorCode.accountClosureNotAllowed
          ? CloseAccountState(refusal: failure.message ?? '')
          : CloseAccountState(failure: failure);
      return false;
    }

    // The screen may go away as the session ends, so nothing is set after.
    state = const CloseAccountState(isSubmitting: true, isClosed: true);
    await session.endClosedAccount();
    return true;
  }
}
