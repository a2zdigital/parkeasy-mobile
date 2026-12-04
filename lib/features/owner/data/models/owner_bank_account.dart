import 'package:app/core/api/json_converters.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'owner_bank_account.freezed.dart';
part 'owner_bank_account.g.dart';

/// What the bank network said about the account. [unknown] stands for a
/// value added to the API after this app was built.
@JsonEnum(valueField: 'wire')
enum BankAccountStatus {
  /// The bank has the account; [OwnerBankAccount.nameAtBank] is its holder.
  verified('verified'),

  /// The bank has no account with this number and IFSC.
  notFound('not_found'),

  /// The check could not be made; a person will check the account.
  unavailable('unavailable'),
  unknown('unknown');

  const BankAccountStatus(this.wire);

  final String wire;
}

/// The bank account the owner is paid to. Only the last digits of the
/// number ever come back.
@freezed
abstract class OwnerBankAccount with _$OwnerBankAccount {
  const factory OwnerBankAccount({
    required String id,
    required String accountHolderName,

    /// Such as `XXXXXX6789`.
    required String accountNumberMasked,
    required String ifsc,
    @JsonKey(unknownEnumValue: BankAccountStatus.unknown)
    required BankAccountStatus status,

    /// The holder's name as the bank has it; null when not checked.
    String? nameAtBank,
    @UtcDateTimeConverter() required DateTime checkedAt,
  }) = _OwnerBankAccount;

  factory OwnerBankAccount.fromJson(Map<String, dynamic> json) =>
      _$OwnerBankAccountFromJson(json);
}
