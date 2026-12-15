import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/money/money.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_segmented_control.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/models/owner_payout.dart';
import 'package:app/features/owner/data/models/owner_upi_id.dart';
import 'package:app/features/owner/state/bank_account_notifier.dart';
import 'package:app/features/owner/state/payout_notifier.dart';
import 'package:app/features/owner/state/upi_id_notifier.dart';
import 'package:app/features/owner/ui/payout_common.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Lets the owner withdraw up to [available] to their verified bank account
/// or to a UPI ID the API says is usable for payouts.
Future<void> showWithdrawSheet(BuildContext context, Money available) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _WithdrawSheet(available: available),
    );

class _WithdrawSheet extends ConsumerStatefulWidget {
  const _WithdrawSheet({required this.available});

  final Money available;

  @override
  ConsumerState<_WithdrawSheet> createState() => _WithdrawSheetState();
}

class _WithdrawSheetState extends ConsumerState<_WithdrawSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _checked = false;

  /// The method the owner picked; null until they pick one.
  PayoutMethod? _method;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String? _amountError(AppLocalizations l10n) {
    final (_, problem) = WithdrawNotifier.parse(_amount.text, widget.available);
    return switch (problem) {
      null => null,
      WithdrawAmountProblem.missing => l10n.payoutAmountMissing,
      WithdrawAmountProblem.invalid => l10n.payoutAmountInvalid,
      WithdrawAmountProblem.overBalance => l10n.payoutAmountOverBalance(
        formatMoney(widget.available),
      ),
    };
  }

  Future<void> _continue(
    PayoutMethod method,
    OwnerBankAccount? account,
    OwnerUpiId? upiId,
  ) async {
    final l10n = context.l10n;
    setState(() => _checked = true);
    final (amount, _) = WithdrawNotifier.parse(_amount.text, widget.available);
    if (amount == null) return;

    final body = switch (method) {
      PayoutMethod.upi => l10n.payoutConfirmUpiBody(
        formatMoney(amount),
        upiId!.upiIdMasked,
        upiId.nameAtBank ?? '',
      ),
      PayoutMethod.bankTransfer => l10n.payoutConfirmBody(
        formatMoney(amount),
        account!.accountHolderName,
        account.accountNumberMasked,
        account.ifsc,
      ),
    };
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.payoutConfirmTitle(formatMoney(amount)),
      body: body,
      confirmLabel: l10n.payoutConfirmAction,
      cancelLabel: l10n.actionCancel,
    );
    if (!confirmed || !mounted) return;
    await ref
        .read(withdrawProvider.notifier)
        .submit(amount, method: method, note: _note.text);
  }

  void _open(String route) {
    Navigator.of(context).pop();
    context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final state = ref.watch(withdrawProvider);
    final bank = ref.watch(bankAccountProvider);
    final upi = ref.watch(upiIdProvider);
    final created = state.created;

    final Widget content;
    if (created != null) {
      final expected = created.expectedPaidBy;
      final locale = Localizations.localeOf(context).toLanguageTag();
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.payoutRequestedTitle, style: text.h2),
          const Gap.md(),
          AppBanner(
            tone: StatusTone.success,
            message: expected == null
                ? l10n.payoutPromiseUnknown
                : l10n.payoutPromise(payoutTime(expected, locale)),
          ),
          const Gap.lg(),
          PrimaryButton(
            label: l10n.payoutDone,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    } else {
      final account = bank.valueOrNull?.account;
      final upiId = upi.valueOrNull?.upiId;
      final bankUsable = account?.status == BankAccountStatus.verified;
      final upiUsable = upiId?.usableForPayouts ?? false;
      final methods = [
        if (bankUsable) PayoutMethod.bankTransfer,
        if (upiUsable) PayoutMethod.upi,
      ];
      final method = methods.contains(_method) ? _method! : methods.firstOrNull;
      final failure = state.failure;
      final notVerified =
          failure?.code == ApiErrorCode.payoutDestinationNotVerified;
      final loaded = bank.hasValue && upi.hasValue;
      // Nothing to pay to yet, or the API refused the destination: point to
      // the setup that is missing.
      final needsSetup = (loaded && methods.isEmpty) || notVerified;
      final loadError = [
        bank,
        upi,
      ].map((value) => value.error).nonNulls.firstOrNull;

      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.payoutWithdrawTitle, style: text.h2),
          const Gap.md(),
          if (needsSetup) ...[
            AppBanner(
              tone: StatusTone.warning,
              message: notVerified
                  ? (method == PayoutMethod.upi
                        ? l10n.errPayoutUpiNotVerified
                        : l10n.errPayoutDestinationNotVerified)
                  : l10n.payoutNeedsDestination,
            ),
            const Gap.md(),
            if (!notVerified || method != PayoutMethod.upi)
              SecondaryButton(
                label: l10n.payoutOpenBank,
                onPressed: () => _open(Routes.ownerBankAccount),
              ),
            if (!notVerified) const Gap.sm(),
            if (!notVerified || method == PayoutMethod.upi)
              SecondaryButton(
                label: l10n.payoutOpenUpiId,
                onPressed: () => _open(Routes.ownerUpiId),
              ),
          ] else ...[
            if (methods.length > 1) ...[
              Text(l10n.payoutMethodLabel, style: text.label),
              const Gap.sm(),
              AppSegmentedControl<PayoutMethod>(
                segments: [
                  (PayoutMethod.bankTransfer, l10n.payoutMethodBank),
                  (PayoutMethod.upi, l10n.payoutMethodUpi),
                ],
                selected: method!,
                onChanged: state.isSubmitting
                    ? (_) {}
                    : (value) => setState(() => _method = value),
              ),
              const Gap.sm(),
            ],
            if (method != null) ...[
              Text(switch (method) {
                PayoutMethod.upi => l10n.payoutToUpi(
                  upiId!.upiIdMasked,
                  upiId.nameAtBank ?? '',
                ),
                PayoutMethod.bankTransfer => l10n.payoutToBank(
                  account!.accountNumberMasked,
                ),
              }, style: text.bodySmall.copyWith(color: colors.textSecondary)),
              const Gap.md(),
            ],
            if (failure != null) ...[
              AppBanner(
                tone: StatusTone.danger,
                message: _failure(l10n, failure),
              ),
              const Gap.md(),
            ],
            if (loadError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.md),
                child: AppBanner(
                  tone: StatusTone.danger,
                  message: l10n.describe(
                    loadError is ApiException
                        ? loadError
                        : const ApiException(code: ApiErrorCode.unknown),
                  ),
                ),
              ),
            AppTextField(
              label: l10n.payoutAmountLabel,
              controller: _amount,
              enabled: !state.isSubmitting,
              prefixText: '${widget.available.currency} ',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                LengthLimitingTextInputFormatter(13),
              ],
              helperText: l10n.payoutAmountHelper(
                formatMoney(widget.available),
              ),
              errorText: _checked ? _amountError(l10n) : null,
              onChanged: (_) => setState(() {}),
            ),
            const Gap.md(),
            AppTextField(
              label: l10n.payoutNoteLabel,
              controller: _note,
              enabled: !state.isSubmitting,
              inputFormatters: [LengthLimitingTextInputFormatter(500)],
            ),
            const Gap.lg(),
            PrimaryButton(
              label: l10n.payoutContinue,
              isLoading: state.isSubmitting,
              onPressed: state.isSubmitting || method == null
                  ? null
                  : () => _continue(method, account, upiId),
            ),
          ],
        ],
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSize.screenPadding,
          0,
          AppSize.screenPadding,
          AppSpace.xl + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(child: content),
      ),
    );
  }

  static String _failure(AppLocalizations l10n, ApiException failure) =>
      switch (failure.code) {
        ApiErrorCode.payoutExceedsBalance => l10n.errPayoutExceedsBalance,
        ApiErrorCode.payoutAlreadyOpen => l10n.errPayoutAlreadyOpen,
        ApiErrorCode.payoutDestinationNotVerified =>
          l10n.errPayoutDestinationNotVerified,
        _ => l10n.describe(failure),
      };
}
