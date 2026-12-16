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
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/core/widgets/secure_area.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/owner/data/models/owner_check_review.dart';
import 'package:app/features/owner/data/models/owner_upi_id.dart';
import 'package:app/features/owner/state/upi_id_notifier.dart';
import 'package:app/features/owner/ui/check_review_panel.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The UPI ID the owner can be paid to, beside the bank account: what is on
/// file and what the check found, and a form to give or change it. Only a
/// masked form ever comes back.
class UpiIdScreen extends ConsumerStatefulWidget {
  const UpiIdScreen({super.key});

  @override
  ConsumerState<UpiIdScreen> createState() => _UpiIdScreenState();
}

class _UpiIdScreenState extends ConsumerState<UpiIdScreen> {
  final _upiId = TextEditingController();
  bool _checked = false;

  /// The owner asked to change a UPI ID that is on file.
  bool _changing = false;

  @override
  void dispose() {
    _upiId.dispose();
    super.dispose();
  }

  String? get _upiIdError =>
      UpiIdNotifier.isValid(_upiId.text) ? null : context.l10n.upiIdInvalid;

  Future<void> _save() async {
    setState(() => _checked = true);
    if (_upiIdError != null) return;
    final saved = await ref.read(upiIdProvider.notifier).save(_upiId.text);
    if (saved && mounted) {
      _upiId.clear();
      setState(() {
        _checked = false;
        _changing = false;
      });
    }
  }

  Future<void> _remove() async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.upiIdRemoveTitle,
      body: l10n.upiIdRemoveBody,
      confirmLabel: l10n.upiIdRemove,
      cancelLabel: l10n.actionCancel,
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;
    await ref.read(upiIdProvider.notifier).remove();
  }

  static String _failureText(
    AppLocalizations l10n,
    ApiException failure,
  ) => switch (failure.code) {
    ApiErrorCode.forbidden ||
    ApiErrorCode.ownerProfileNotFound => l10n.upiIdNotOwner,
    ApiErrorCode.validationFailed => l10n.upiIdRejected,
    ApiErrorCode.bankAccountCheckLimitReached => l10n.errUpiIdCheckLimitReached,
    ApiErrorCode.upiIdNotFound => l10n.errUpiIdNotFound,
    ApiErrorCode.ownerCheckReviewNotAllowed => l10n.errCheckReviewNotAllowed,
    _ => l10n.describe(failure),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final upi = ref.watch(upiIdProvider);
    final state = upi.valueOrNull;
    final busy = state?.busy;
    final failure = state?.failure;
    final upiId = state?.upiId;
    // One that exists, or one that could not be checked yet, is done: show
    // the result. One that was not found needs the form.
    final showResult =
        upiId != null && upiId.status != UpiIdStatus.notFound && !_changing;
    // Not usable for payouts: the owner may go on without it (it is
    // optional), and may ask our team to check it.
    final unconfirmed =
        upiId != null &&
        !upiId.usableForPayouts &&
        upiId.verifiedBy != VerifiedBy.staff;
    final review = upiId == null
        ? null
        : CheckReviewPanel(
            verifiedBy: upiId.verifiedBy,
            review: upiId.manualReview,
            nextRetryAt: upiId.nextRetryAt,
            checkUnavailable:
                upiId.status == UpiIdStatus.unavailable ||
                upiId.status == UpiIdStatus.unknown,
            canAsk: unconfirmed,
            isAsking: busy == UpiIdAction.askingStaff,
            onAsk: busy != null
                ? null
                : () => ref.read(upiIdProvider.notifier).askStaff(),
          );
    void finish() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(Routes.ownerProfile);
      }
    }

    final failureBanner = failure == null
        ? null
        : AppBanner(
            tone: StatusTone.danger,
            message: _failureText(l10n, failure),
          );

    final Widget body;
    if (upi case AsyncError(:final error) when state == null) {
      body = ErrorState(
        failure: error is ApiException
            ? error
            : const ApiException(code: ApiErrorCode.unknown),
        message: error is ApiException ? _failureText(l10n, error) : null,
        onRetry: () => ref.invalidate(upiIdProvider),
      );
    } else if (state == null) {
      body = const Column(children: [Gap.lg(), SkeletonCard()]);
    } else if (showResult) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.lg(),
          _UpiIdCard(upiId: upiId),
          ?review,
          if (failureBanner != null) ...[const Gap.sm(), failureBanner],
          const Gap.md(),
          SecondaryButton(
            label: l10n.upiIdCheckAgain,
            isLoading: busy == UpiIdAction.verifying,
            onPressed: busy != null
                ? null
                : () => ref.read(upiIdProvider.notifier).verify(),
          ),
          const Gap.sm(),
          Wrap(
            spacing: AppSpace.md,
            children: [
              TextAction(
                label: l10n.upiIdChange,
                onPressed: busy != null
                    ? null
                    : () => setState(() => _changing = true),
              ),
              TextAction(
                label: l10n.upiIdRemove,
                isDestructive: true,
                onPressed: busy != null ? null : _remove,
              ),
            ],
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          Text(
            l10n.upiIdIntro,
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          if (upiId != null) ...[
            const Gap.lg(),
            _UpiIdCard(upiId: upiId),
            ?review,
            SectionHeader(l10n.upiIdChangeTitle),
          ] else
            const Gap.lg(),
          AppTextField(
            label: l10n.upiIdLabel,
            hintText: l10n.upiIdHint,
            helperText: l10n.upiIdHelp,
            controller: _upiId,
            enabled: busy == null,
            errorText: _checked ? _upiIdError : null,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
              LengthLimitingTextInputFormatter(321),
            ],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
          ),
          if (failureBanner != null) ...[const Gap.sm(), failureBanner],
          if (failure?.code == ApiErrorCode.providerCheckInProgress)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.actionTryAgain,
                onPressed: busy != null ? null : _save,
              ),
            ),
          if (upiId != null && busy != UpiIdAction.saving) ...[
            const Gap.sm(),
            Wrap(
              spacing: AppSpace.md,
              children: [
                // UPI is optional: a failed check never holds the owner up.
                TextAction(
                  label: l10n.upiIdContinueWithout,
                  onPressed: busy != null ? null : finish,
                ),
                TextAction(
                  label: l10n.upiIdRemove,
                  isDestructive: true,
                  onPressed: busy != null ? null : _remove,
                ),
              ],
            ),
          ],
          const Gap.lg(),
        ],
      );
    }

    // No screenshots while payment details are on screen.
    return SecureArea(
      child: AppScaffold(
        title: l10n.upiIdTitle,
        body: body,
        bottom: state == null
            ? null
            : showResult
            ? PrimaryButton(
                label: unconfirmed
                    ? l10n.upiIdContinueWithout
                    : l10n.bankContinue,
                onPressed: busy != null ? null : finish,
              )
            : PrimaryButton(
                label: l10n.upiIdSave,
                isLoading: busy == UpiIdAction.saving,
                onPressed: busy != null ? null : _save,
              ),
      ),
    );
  }
}

class _UpiIdCard extends StatelessWidget {
  const _UpiIdCard({required this.upiId});

  final OwnerUpiId upiId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final name = upiId.nameAtBank;
    final (tone, label, body) = switch (upiId.status) {
      UpiIdStatus.verified when !upiId.nameMatches => (
        StatusTone.danger,
        l10n.upiIdStatusNameMismatch,
        name == null
            ? l10n.upiIdNameMismatchNoName
            : l10n.upiIdNameMismatch(name),
      ),
      UpiIdStatus.verified => (
        StatusTone.success,
        l10n.bankStatusVerified,
        name == null ? l10n.upiIdVerifiedNoName : l10n.upiIdVerifiedBody(name),
      ),
      UpiIdStatus.notFound => (
        StatusTone.danger,
        l10n.bankStatusNotFound,
        l10n.upiIdNotFoundBody,
      ),
      UpiIdStatus.unavailable || UpiIdStatus.unknown => (
        StatusTone.warning,
        l10n.bankStatusUnavailable,
        l10n.upiIdUnavailableBody,
      ),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(upiId.upiIdMasked, style: text.h3)),
              StatusChip(tone: tone, label: label),
            ],
          ),
          if (name != null) ...[
            const Gap.xs(),
            Text(
              l10n.upiIdNameLine(name),
              style: text.body.copyWith(color: colors.textSecondary),
            ),
          ],
          const Gap.md(),
          AppBanner(tone: tone, message: body),
        ],
      ),
    );
  }
}
