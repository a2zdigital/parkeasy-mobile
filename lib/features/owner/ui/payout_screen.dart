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
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/copyable_detail.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/owner/data/models/owner_payout.dart';
import 'package:app/features/owner/state/payout_notifier.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/features/owner/ui/payout_common.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One payout, exactly as the API reports it, with the owner's one action
/// on it: reporting that a paid payout did not arrive.
class PayoutScreen extends ConsumerWidget {
  const PayoutScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final payout = ref.watch(ownerPayoutProvider(id));

    return AppScaffold(
      title: l10n.payoutDetailTitle,
      body: switch (payout) {
        AsyncData(:final value) => _Details(payout: value),
        AsyncError(:final error) => ErrorState(
          failure: error is ApiException
              ? error
              : const ApiException(code: ApiErrorCode.unknown),
          message: error is ApiException ? ownerAccessText(l10n, error) : null,
          onRetry: () => ref.invalidate(ownerPayoutProvider(id)),
        ),
        _ => const Padding(
          padding: EdgeInsets.only(top: AppSpace.md),
          child: SkeletonCard(),
        ),
      },
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details({required this.payout});

  final OwnerPayout payout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final destination = payout.destination;
    final expected = payout.expectedPaidBy;
    final paidAt = payout.paidAt;
    final utr = payout.utr;
    final until = payout.notReceivedReportUntil;
    final report = payout.notReceived;
    final reporting = ref.watch(payoutNotReceivedProvider(payout.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Gap.md(),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusChip(
                tone: payoutStatusTone(payout.status),
                label: payoutStatusLabel(l10n, payout.status),
              ),
              const Gap.sm(),
              Text(
                formatMoney(Money(payout.amount, payout.currency)),
                style: text.h2.copyWith(fontFeatures: text.price.fontFeatures),
              ),
              const Gap.md(),
              _Row(l10n.payoutReference, payout.reference),
              _Row(
                l10n.payoutRequestedOn,
                payoutTime(payout.createdAt, locale),
              ),
              if (expected != null && paidAt == null)
                _Row(l10n.payoutExpectedBy, payoutTime(expected, locale)),
              if (paidAt != null)
                _Row(l10n.payoutPaidOn, payoutTime(paidAt, locale)),
            ],
          ),
        ),
        if (utr != null) ...[
          const Gap.md(),
          AppCard(
            child: CopyableDetail(
              icon: Icons.receipt_long_outlined,
              label: l10n.payoutUtr,
              value: utr,
              copyLabel: l10n.payoutCopyUtr,
            ),
          ),
        ],
        if (destination != null) ...[
          const Gap.md(),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.payoutDestination, style: text.h3),
                const Gap.sm(),
                if (destination.accountHolder case final holder?)
                  Text(holder, style: text.body),
                if (destination.accountNumberMasked case final account?)
                  Text(
                    l10n.payoutAccountLine(account, destination.ifsc ?? ''),
                    style: text.bodySmall.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                if (destination.upiIdMasked case final upi?)
                  Text(
                    l10n.payoutUpiLine(upi),
                    style: text.bodySmall.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (report != null) ...[
          const Gap.md(),
          _Report(report: report, locale: locale),
        ],
        if (reporting.failure case final failure?) ...[
          const Gap.md(),
          AppBanner(
            tone: StatusTone.danger,
            message: failure.code == ApiErrorCode.payoutNotReceivedWindowClosed
                ? l10n.errPayoutNotReceivedWindowClosed
                : l10n.describe(failure),
          ),
        ],
        if (payout.canReportNotReceived) ...[
          const Gap.lg(),
          if (until != null) ...[
            Text(
              l10n.payoutNotReceivedUntil(payoutTime(until, locale)),
              style: text.bodySmall.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            const Gap.sm(),
          ],
          SecondaryButton(
            label: l10n.payoutNotReceivedAction,
            isLoading: reporting.isSubmitting,
            onPressed: reporting.isSubmitting
                ? null
                : () => _reportNotReceived(context, ref),
          ),
        ],
        const Gap.xl(),
      ],
    );
  }

  Future<void> _reportNotReceived(BuildContext context, WidgetRef ref) async {
    final note = await showDialog<String>(
      context: context,
      builder: (context) => const _NotReceivedDialog(),
    );
    if (note == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final sent = context.l10n.payoutNotReceivedSent;
    final ok = await ref
        .read(payoutNotReceivedProvider(payout.id).notifier)
        .report(note: note);
    if (ok) messenger?.showSnackBar(SnackBar(content: Text(sent)));
  }
}

class _Report extends StatelessWidget {
  const _Report({required this.report, required this.locale});

  final PayoutNotReceived report;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final muted = text.bodySmall.copyWith(color: context.colors.textSecondary);
    final note = report.note;
    final ourNote = report.resolutionNote;

    final (StatusTone tone, String message) = switch (report.resolution) {
      NotReceivedResolution.confirmed => (
        StatusTone.info,
        l10n.payoutNotReceivedConfirmed,
      ),
      NotReceivedResolution.reversed => (
        StatusTone.success,
        l10n.payoutNotReceivedReversed,
      ),
      NotReceivedResolution.unknown || null => (
        StatusTone.warning,
        l10n.payoutNotReceivedReported(payoutTime(report.reportedAt, locale)),
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBanner(tone: tone, message: message),
        if (note != null && note.isNotEmpty) ...[
          const Gap.sm(),
          Text(l10n.payoutYourNote(note), style: muted),
        ],
        if (ourNote != null && ourNote.isNotEmpty) ...[
          const Gap.xs(),
          Text(l10n.payoutOurNote(ourNote), style: muted),
        ],
      ],
    );
  }
}

/// Asks for an optional note; returns it ('' for none), or null when the
/// owner backed out.
class _NotReceivedDialog extends StatefulWidget {
  const _NotReceivedDialog();

  @override
  State<_NotReceivedDialog> createState() => _NotReceivedDialogState();
}

class _NotReceivedDialogState extends State<_NotReceivedDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;

    return Dialog(
      backgroundColor: context.colors.surface,
      surfaceTintColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.sheet)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.payoutNotReceivedTitle, style: text.h3),
            const Gap.sm(),
            Text(
              l10n.payoutNotReceivedBody,
              style: text.body.copyWith(color: context.colors.textSecondary),
            ),
            const Gap.md(),
            AppTextField(
              label: l10n.payoutNoteLabel,
              controller: _note,
              inputFormatters: [LengthLimitingTextInputFormatter(500)],
            ),
            const Gap.lg(),
            PrimaryButton(
              label: l10n.payoutNotReceivedSend,
              onPressed: () => Navigator.of(context).pop(_note.text),
            ),
            const Gap.sm(),
            TextAction(
              label: l10n.actionCancel,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
    child: MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: context.text.bodySmall.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: context.text.bodySmall,
            ),
          ),
        ],
      ),
    ),
  );
}
