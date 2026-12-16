import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/api/idempotent_attempt.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final bankAccountProvider =
    AsyncNotifierProvider.autoDispose<BankAccountNotifier, BankAccountState>(
      BankAccountNotifier.new,
    );

class BankAccountState {
  const BankAccountState({
    this.account,
    this.isSaving = false,
    this.isAskingStaff = false,
    this.failure,
  });

  /// The account on file; null when none was given.
  final OwnerBankAccount? account;
  final bool isSaving;

  /// Asking our team to check the account.
  final bool isAskingStaff;
  final ApiException? failure;

  bool get isBusy => isSaving || isAskingStaff;
}

/// The bank account the owner is paid to. Saving it asks the API, which
/// checks it with the bank network; the result is its status.
class BankAccountNotifier extends AutoDisposeAsyncNotifier<BankAccountState> {
  /// The bank check is billed: one key per attempt, reused on a retry.
  late final IdempotentAttempt _attempt = IdempotentAttempt(
    newKey: ref.read(idempotencyKeyFactoryProvider),
    wait: ref.read(retryDelayProvider),
  );
  Object? _sent;

  @override
  Future<BankAccountState> build() async => BankAccountState(
    account: await ref.watch(ownerRepositoryProvider).bankAccount(),
  );

  /// True when the API saved the account, whatever the bank said about it.
  Future<bool> save({
    required String holderName,
    required String accountNumber,
    required String accountNumberConfirmation,
    required String ifsc,
  }) async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return false;

    state = AsyncData(
      BankAccountState(account: current.account, isSaving: true),
    );
    final details = (
      holderName.trim(),
      accountNumber,
      accountNumberConfirmation,
      ifsc.trim().toUpperCase(),
    );
    // Different details are a different request: a new key.
    if (details != _sent) _attempt.reset();
    _sent = details;
    try {
      final repository = ref.read(ownerRepositoryProvider);
      final account = await _attempt.run(
        (key) => repository.saveBankAccount(
          holderName: details.$1,
          accountNumber: details.$2,
          accountNumberConfirmation: details.$3,
          ifsc: details.$4,
          idempotencyKey: key,
        ),
      );
      state = AsyncData(BankAccountState(account: account));
      return true;
    } on ApiException catch (failure) {
      state = AsyncData(
        BankAccountState(account: current.account, failure: failure),
      );
      return false;
    }
  }

  /// Asks our team to check the account the automatic check could not
  /// confirm. True when the request was made; a refusal is kept in the
  /// state.
  Future<bool> askStaff() async {
    final current = state.valueOrNull;
    if (current == null || current.isBusy) return false;

    state = AsyncData(
      BankAccountState(account: current.account, isAskingStaff: true),
    );
    try {
      final account = await ref
          .read(ownerRepositoryProvider)
          .requestBankAccountReview();
      state = AsyncData(BankAccountState(account: account));
      return true;
    } on ApiException catch (failure) {
      state = AsyncData(
        BankAccountState(
          account: failure.code == ApiErrorCode.bankAccountNotFound
              ? null
              : current.account,
          failure: failure,
        ),
      );
      return false;
    }
  }
}
