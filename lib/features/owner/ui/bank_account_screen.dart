import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/secure_area.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/models/owner_check_review.dart';
import 'package:app/features/owner/state/bank_account_notifier.dart';
import 'package:app/features/owner/ui/check_review_panel.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The bank account the owner is paid to: what is on file and what the
/// bank said about it, and a form to give or change it. The number is typed
/// twice; only its last digits ever come back.
class BankAccountScreen extends ConsumerStatefulWidget {
  const BankAccountScreen({super.key});

  @override
  ConsumerState<BankAccountScreen> createState() => _BankAccountScreenState();
}

class _BankAccountScreenState extends ConsumerState<BankAccountScreen> {
  final _holder = TextEditingController();
  final _number = TextEditingController();
  final _numberAgain = TextEditingController();
  final _ifsc = TextEditingController();
  bool _checked = false;

  /// The owner asked to change an account that is on file.
  bool _changing = false;

  static final _ifscFormat = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
  static final _numberFormat = RegExp(r'^[A-Z0-9]{6,20}$');

  @override
  void dispose() {
    _holder.dispose();
    _number.dispose();
    _numberAgain.dispose();
    _ifsc.dispose();
    super.dispose();
  }

  static String _cleanNumber(String text) =>
      text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

  String? get _holderError =>
      _holder.text.trim().length < 2 ? context.l10n.bankHolderMissing : null;

  String? get _numberError => _numberFormat.hasMatch(_cleanNumber(_number.text))
      ? null
      : context.l10n.bankNumberInvalid;

  String? get _numberAgainError =>
      _cleanNumber(_number.text) == _cleanNumber(_numberAgain.text)
      ? null
      : context.l10n.bankNumberMismatch;

  String? get _ifscError =>
      _ifscFormat.hasMatch(_ifsc.text.trim().toUpperCase())
      ? null
      : context.l10n.bankIfscInvalid;

  Future<void> _save() async {
    setState(() => _checked = true);
    if (_holderError != null ||
        _numberError != null ||
        _numberAgainError != null ||
        _ifscError != null) {
      return;
    }
    final saved = await ref
        .read(bankAccountProvider.notifier)
        .save(
          holderName: _holder.text,
          accountNumber: _cleanNumber(_number.text),
          accountNumberConfirmation: _cleanNumber(_numberAgain.text),
          ifsc: _ifsc.text,
        );
    if (saved && mounted) {
      _number.clear();
      _numberAgain.clear();
      setState(() {
        _checked = false;
        _changing = false;
      });
    }
  }

  static String _failureText(AppLocalizations l10n, ApiException failure) =>
      switch (failure.code) {
        ApiErrorCode.forbidden ||
        ApiErrorCode.ownerProfileNotFound => l10n.bankNotOwner,
        ApiErrorCode.validationFailed => l10n.bankInvalid,
        ApiErrorCode.bankAccountNotFound => l10n.errBankAccountNotFound,
        ApiErrorCode.ownerCheckReviewNotAllowed =>
          l10n.errCheckReviewNotAllowed,
        _ => l10n.describe(failure),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final bank = ref.watch(bankAccountProvider);
    final state = bank.valueOrNull;
    final saving = state?.isBusy ?? false;
    final failure = state?.failure;
    final account = state?.account;
    // A verified account, or one the bank could not be asked about yet, is
    // done: show the result. One the bank does not have needs the form.
    final showResult =
        account != null &&
        account.status != BankAccountStatus.notFound &&
        !_changing;
    void finish() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(Routes.owner);
      }
    }

    final Widget body;
    if (bank case AsyncError(:final error) when state == null) {
      body = ErrorState(
        failure: error is ApiException
            ? error
            : const ApiException(code: ApiErrorCode.unknown),
        message: error is ApiException ? _failureText(l10n, error) : null,
        onRetry: () => ref.invalidate(bankAccountProvider),
      );
    } else if (state == null) {
      body = const Column(children: [Gap.lg(), SkeletonCard()]);
    } else if (showResult) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.lg(),
          _AccountCard(account: account),
          CheckReviewPanel(
            verifiedBy: account.verifiedBy,
            review: account.manualReview,
            nextRetryAt: account.nextRetryAt,
            checkUnavailable:
                account.status == BankAccountStatus.unavailable ||
                account.status == BankAccountStatus.unknown,
            // The bank could not be asked: our team can check it instead.
            canAsk:
                account.status != BankAccountStatus.verified &&
                account.verifiedBy != VerifiedBy.staff,
            isAsking: state.isAskingStaff,
            onAsk: saving
                ? null
                : () => ref.read(bankAccountProvider.notifier).askStaff(),
          ),
          if (failure != null) ...[
            const Gap.sm(),
            AppBanner(
              tone: StatusTone.danger,
              message: _failureText(l10n, failure),
            ),
          ],
          const Gap.sm(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: l10n.bankChangeAccount,
              onPressed: saving ? null : () => setState(() => _changing = true),
            ),
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          Text(
            l10n.bankIntro,
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          if (account != null) ...[
            const Gap.lg(),
            _AccountCard(account: account),
            SectionHeader(l10n.bankChangeTitle),
          ] else
            const Gap.lg(),
          AppTextField(
            label: l10n.bankHolderLabel,
            hintText: l10n.bankHolderHint,
            controller: _holder,
            enabled: !saving,
            errorText: _checked ? _holderError : null,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            inputFormatters: [LengthLimitingTextInputFormatter(100)],
            onChanged: (_) => setState(() {}),
          ),
          const Gap.md(),
          AppTextField(
            label: l10n.bankNumberLabel,
            controller: _number,
            enabled: !saving,
            errorText: _checked ? _numberError : null,
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(40),
            ],
            onChanged: (_) => setState(() {}),
          ),
          const Gap.md(),
          AppTextField(
            label: l10n.bankNumberAgainLabel,
            controller: _numberAgain,
            enabled: !saving,
            errorText: _checked ? _numberAgainError : null,
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(40),
            ],
            onChanged: (_) => setState(() {}),
          ),
          const Gap.md(),
          AppTextField(
            label: l10n.bankIfscLabel,
            hintText: l10n.bankIfscHint,
            helperText: l10n.bankIfscHelp,
            controller: _ifsc,
            enabled: !saving,
            errorText: _checked ? _ifscError : null,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(11),
            ],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
          ),
          if (failure != null) ...[
            const Gap.sm(),
            AppBanner(
              tone: StatusTone.danger,
              message: _failureText(l10n, failure),
            ),
            if (failure.code == ApiErrorCode.providerCheckInProgress)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextAction(
                  label: l10n.actionTryAgain,
                  onPressed: saving ? null : _save,
                ),
              ),
          ],
          const Gap.lg(),
        ],
      );
    }

    // No screenshots while bank details are on screen.
    return SecureArea(
      child: AppScaffold(
        title: l10n.bankTitle,
        body: body,
        bottom: state == null
            ? null
            : showResult
            ? PrimaryButton(label: l10n.bankContinue, onPressed: finish)
            : PrimaryButton(
                label: l10n.bankSave,
                isLoading: saving,
                onPressed: saving ? null : _save,
              ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});

  final OwnerBankAccount account;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final (tone, label, body) = switch (account.status) {
      BankAccountStatus.verified => (
        StatusTone.success,
        l10n.bankStatusVerified,
        switch (account.nameAtBank) {
          final name? => l10n.bankVerifiedBody(name),
          null => l10n.bankVerifiedNoName,
        },
      ),
      BankAccountStatus.notFound => (
        StatusTone.danger,
        l10n.bankStatusNotFound,
        l10n.bankNotFoundBody,
      ),
      BankAccountStatus.unavailable || BankAccountStatus.unknown => (
        StatusTone.warning,
        l10n.bankStatusUnavailable,
        l10n.bankUnavailableBody,
      ),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(account.accountHolderName, style: text.h3)),
              StatusChip(tone: tone, label: label),
            ],
          ),
          const Gap.xs(),
          Text(
            l10n.bankAccountLine(account.accountNumberMasked, account.ifsc),
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          const Gap.md(),
          AppBanner(tone: tone, message: body),
        ],
      ),
    );
  }
}
