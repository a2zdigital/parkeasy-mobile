import 'package:app/core/api/api_exception.dart';
import 'package:app/core/money/money.dart';
import 'package:app/features/booking/state/create_booking_notifier.dart';
import 'package:app/features/owner/data/models/owner_payout.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/owner/state/owner_lists.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One of the owner's payouts, for its detail screen.
final ownerPayoutProvider = FutureProvider.autoDispose
    .family<OwnerPayout, String>(
      (ref, id) => ref.watch(ownerRepositoryProvider).payout(id),
    );

/// Why a typed withdrawal amount cannot be sent.
enum WithdrawAmountProblem { missing, invalid, overBalance }

class WithdrawState {
  const WithdrawState({this.isSubmitting = false, this.created, this.failure});

  final bool isSubmitting;

  /// The request the API created; its `expectedPaidBy` is the promise.
  final OwnerPayout? created;
  final ApiException? failure;
}

final withdrawProvider =
    NotifierProvider.autoDispose<WithdrawNotifier, WithdrawState>(
      WithdrawNotifier.new,
    );

/// Asks for part of the balance to be paid to the owner's verified bank
/// account or usable UPI ID.
///
/// One idempotency key per attempt: a retry after a lost answer reuses it,
/// so the API cannot create two requests. A definite refusal starts over
/// with a new key.
class WithdrawNotifier extends AutoDisposeNotifier<WithdrawState> {
  static final RegExp _amount = RegExp(r'^\d{1,10}(\.\d{1,2})?$');

  String? _key;

  @override
  WithdrawState build() => const WithdrawState();

  /// The amount typed, as money, or the reason it cannot be sent. The
  /// largest amount is the balance the API reported; the API checks again.
  static (Money?, WithdrawAmountProblem?) parse(String input, Money available) {
    final typed = input.trim().replaceAll(',', '');
    if (typed.isEmpty) return (null, WithdrawAmountProblem.missing);
    if (!_amount.hasMatch(typed)) return (null, WithdrawAmountProblem.invalid);
    final amount = Money.parse(typed, available.currency);
    if (amount.isZero) return (null, WithdrawAmountProblem.invalid);
    if (amount.compareTo(available) > 0) {
      return (null, WithdrawAmountProblem.overBalance);
    }
    return (amount, null);
  }

  Future<void> submit(
    Money amount, {
    PayoutMethod method = PayoutMethod.bankTransfer,
    String? note,
  }) async {
    if (state.isSubmitting || state.created != null) return;

    final key = _key ??= ref.read(idempotencyKeyFactoryProvider)();
    state = const WithdrawState(isSubmitting: true);
    final trimmed = note?.trim();
    try {
      final payout = await ref
          .read(ownerRepositoryProvider)
          .withdraw(
            amount: amount,
            idempotencyKey: key,
            method: method,
            note: trimmed == null || trimmed.isEmpty ? null : trimmed,
          );
      _key = null;
      ref
        ..invalidate(ownerEarningsProvider)
        ..invalidate(ownerPayoutsProvider);
      state = WithdrawState(created: payout);
    } on ApiException catch (failure) {
      if (!failure.isTransient) _key = null;
      state = WithdrawState(failure: failure);
    }
  }
}

class NotReceivedState {
  const NotReceivedState({
    this.isSubmitting = false,
    this.reported,
    this.failure,
  });

  final bool isSubmitting;

  /// The payout after the report.
  final OwnerPayout? reported;
  final ApiException? failure;
}

final payoutNotReceivedProvider = NotifierProvider.autoDispose
    .family<PayoutNotReceivedNotifier, NotReceivedState, String>(
      PayoutNotReceivedNotifier.new,
    );

/// Reports that a paid payout did not arrive. Allowed once, within the
/// window the API states; the API decides.
class PayoutNotReceivedNotifier
    extends AutoDisposeFamilyNotifier<NotReceivedState, String> {
  @override
  NotReceivedState build(String arg) => const NotReceivedState();

  /// True when the API recorded the report.
  Future<bool> report({String? note}) async {
    if (state.isSubmitting) return false;
    state = const NotReceivedState(isSubmitting: true);
    final trimmed = note?.trim();
    try {
      final payout = await ref
          .read(ownerRepositoryProvider)
          .reportPayoutNotReceived(
            arg,
            note: trimmed == null || trimmed.isEmpty ? null : trimmed,
          );
      ref
        ..invalidate(ownerPayoutProvider(arg))
        ..invalidate(ownerPayoutsProvider);
      state = NotReceivedState(reported: payout);
      return true;
    } on ApiException catch (failure) {
      // The window may have closed: show the payout as it is now.
      ref.invalidate(ownerPayoutProvider(arg));
      state = NotReceivedState(failure: failure);
      return false;
    }
  }
}
