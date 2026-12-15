import 'package:app/core/api/api_exception.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final bankAccountProvider =
    AsyncNotifierProvider.autoDispose<BankAccountNotifier, BankAccountState>(
      BankAccountNotifier.new,
    );

class BankAccountState {
  const BankAccountState({this.account, this.isSaving = false, this.failure});

  /// The account on file; null when none was given.
  final OwnerBankAccount? account;
  final bool isSaving;
  final ApiException? failure;
}

/// The bank account the owner is paid to. Saving it asks the API, which
/// checks it with the bank network; the result is its status.
class BankAccountNotifier extends AutoDisposeAsyncNotifier<BankAccountState> {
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
    if (current == null || current.isSaving) return false;

    state = AsyncData(
      BankAccountState(account: current.account, isSaving: true),
    );
    try {
      final account = await ref
          .read(ownerRepositoryProvider)
          .saveBankAccount(
            holderName: holderName.trim(),
            accountNumber: accountNumber,
            accountNumberConfirmation: accountNumberConfirmation,
            ifsc: ifsc.trim().toUpperCase(),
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
}
