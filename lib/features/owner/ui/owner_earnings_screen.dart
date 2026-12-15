import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/money/money.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/motion/motion.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/cursor_list_view.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/owner/data/models/earning_entry.dart';
import 'package:app/features/owner/data/models/earning_kind.dart';
import 'package:app/features/owner/data/models/owner_earnings.dart';
import 'package:app/features/owner/data/models/owner_payout.dart';
import 'package:app/features/owner/state/owner_lists.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/features/owner/ui/payout_common.dart';
import 'package:app/features/owner/ui/withdraw_sheet.dart';
import 'package:app/l10n/l10n.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The owner's money position, exactly as the API reports it. The app
/// adds nothing up.
class OwnerEarningsScreen extends ConsumerWidget {
  const OwnerEarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final summary = ref.watch(ownerEarningsProvider);
    final payouts = ref.watch(ownerPayoutsProvider);
    final entries = ref.watch(ownerEarningEntriesProvider);
    final notifier = ref.read(ownerEarningEntriesProvider.notifier);
    final locale = Localizations.localeOf(context).toLanguageTag();

    final Widget header = summary.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: AppSpace.md),
        child: SkeletonCard(),
      ),
      error: (error, _) {
        final failure = error is ApiException
            ? error
            : const ApiException(code: ApiErrorCode.unknown);
        return ErrorState(
          failure: failure,
          message: ownerAccessText(l10n, failure),
          onRetry: () => ref.invalidate(ownerEarningsProvider),
        );
      },
      data: (earnings) => _Summary(earnings: earnings),
    );

    return AppScaffold(
      title: l10n.ownerTabEarnings,
      scrollable: false,
      body: CursorListView<EarningEntry>(
        state: entries,
        onRefresh: () async {
          ref.invalidate(ownerEarningsProvider);
          ref.invalidate(ownerPayoutsProvider);
          await notifier.load();
        },
        onLoadMore: notifier.loadMore,
        // The summary above already explains an access problem.
        errorText: (failure) => ownerAccessText(l10n, failure),
        header: summary.hasError
            ? header
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  header,
                  SectionHeader(l10n.earningsPayouts),
                  _Payouts(payouts: payouts, locale: locale),
                  SectionHeader(l10n.earningsEntries),
                ],
              ),
        empty: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.xl),
          child: Text(
            l10n.earningsEntriesEmpty,
            style: context.text.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
        itemBuilder: (context, entry) =>
            _EntryCard(entry: entry, locale: locale),
      ),
    );
  }
}

bool _nonZero(Decimal? amount) => amount != null && amount != Decimal.zero;

class _Summary extends StatelessWidget {
  const _Summary({required this.earnings});

  final OwnerEarnings earnings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String money(Decimal amount) =>
        formatMoney(Money(amount, earnings.currency));

    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md),
      child: Column(
        children: [
          // What is coming to the owner leads, on navy; what they owe the
          // platform follows as an ordinary card.
          _Tile(
            label: l10n.earningsPayable,
            money: earnings.payable,
            hint: l10n.earningsPayableHint,
            isHero: true,
          ),
          // The balance is the most the owner can ask for; the API checks
          // what is eligible.
          if (earnings.payableBalance > Decimal.zero) ...[
            const Gap.md(),
            PrimaryButton(
              label: l10n.payoutWithdraw,
              onPressed: () => showWithdrawSheet(context, earnings.payable),
            ),
          ],
          const Gap.md(),
          _Tile(
            label: l10n.earningsOwed,
            money: earnings.owed,
            hint: l10n.earningsOwedHint,
          ),
          const Gap.md(),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.earningsOnline, style: context.text.h3),
                const Gap.sm(),
                _Line(l10n.earningsCollected, money(earnings.online.collected)),
                _Line(
                  l10n.earningsCommission,
                  money(earnings.online.commission),
                ),
                _Line(l10n.earningsRefunded, money(earnings.online.refunded)),
                if (_nonZero(earnings.online.commissionTax))
                  _Line(
                    l10n.earningsCommissionGst,
                    money(earnings.online.commissionTax!),
                  ),
                if (_nonZero(earnings.online.tcs))
                  _Line(l10n.earningsTcs, money(earnings.online.tcs!)),
                if (_nonZero(earnings.online.parkingGst))
                  _Line(
                    l10n.earningsParkingGst,
                    money(earnings.online.parkingGst!),
                  ),
                _Line(l10n.earningsEarned, money(earnings.online.earned)),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpace.md),
                  child: Divider(),
                ),
                Text(l10n.earningsOnSite, style: context.text.h3),
                const Gap.sm(),
                _Line(l10n.earningsCollected, money(earnings.onSite.collected)),
                _Line(
                  l10n.earningsCommission,
                  money(earnings.onSite.commission),
                ),
                if (_nonZero(earnings.onSite.commissionTax))
                  _Line(
                    l10n.earningsCommissionGst,
                    money(earnings.onSite.commissionTax!),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.money,
    required this.hint,
    this.isHero = false,
  });

  final String label;
  final Money money;
  final String hint;
  final bool isHero;

  /// Part-way figures go through a double for the animation only; the
  /// final text is formatted from the exact decimal.
  String _format(double shown) {
    final target = money.amount.toDouble();
    if (shown >= target) return formatMoney(money);
    return formatMoney(
      Money(Decimal.parse(shown.toStringAsFixed(2)), money.currency),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    final soft = isHero
        ? colors.onNavy.withValues(alpha: AppOpacity.mutedOnNavy)
        : colors.textSecondary;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.label.copyWith(color: soft)),
        const Gap.xs(),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: CountUpText(
            value: money.amount.toDouble(),
            format: _format,
            style: isHero
                ? text.display.copyWith(
                    color: colors.onNavy,
                    fontFeatures: text.price.fontFeatures,
                  )
                : text.h2.copyWith(fontFeatures: text.price.fontFeatures),
          ),
        ),
        const Gap.xs(),
        Text(hint, style: text.bodySmall.copyWith(color: soft)),
      ],
    );

    return MergeSemantics(
      child: isHero
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryPressed,
                borderRadius: AppRadius.cardAll,
                boxShadow: AppShadows.card(colors),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: SizedBox(width: double.infinity, child: content),
              ),
            )
          : AppCard(
              child: SizedBox(width: double.infinity, child: content),
            ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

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
          Text(
            value,
            style: context.text.bodySmall.copyWith(
              fontFeatures: context.text.price.fontFeatures,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The newest payouts. A failure here does not hide the rest of the screen.
class _Payouts extends StatelessWidget {
  const _Payouts({required this.payouts, required this.locale});

  final AsyncValue<List<OwnerPayout>> payouts;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final muted = text.body.copyWith(color: colors.textSecondary);

    return payouts.when(
      loading: () => const SkeletonCard(),
      error: (error, _) => Text(
        error is ApiException
            ? l10n.describe(error)
            : l10n.earningsPayoutsEmpty,
        style: muted,
      ),
      data: (items) => items.isEmpty
          ? Text(l10n.earningsPayoutsEmpty, style: muted)
          : Column(
              children: [
                for (final (index, payout) in items.indexed) ...[
                  if (index > 0) const Gap.sm(),
                  _PayoutRow(payout: payout, locale: locale),
                ],
              ],
            ),
    );
  }
}

/// One payout in the history: status, amount, date, and the UTR once paid.
class _PayoutRow extends StatelessWidget {
  const _PayoutRow({required this.payout, required this.locale});

  final OwnerPayout payout;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final utr = payout.utr;

    return AppCard(
      onTap: () => context.push(Routes.ownerPayout(payout.id)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(payoutStatusLabel(l10n, payout.status), style: text.body),
                const Gap.xs(),
                Text(
                  '${payout.reference} · '
                  '${payoutTime(payout.paidAt ?? payout.createdAt, locale)}',
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
                if (utr != null) ...[
                  const Gap.xs(),
                  Text(
                    l10n.payoutUtrRow(utr),
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          const Gap.md(),
          Text(
            formatMoney(Money(payout.amount, payout.currency)),
            style: text.price,
          ),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.locale});

  final EarningEntry entry;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;

    // What matters about an entry depends on its kind: the owner's share
    // for online bookings, the commission they owe for on-site ones.
    final (String kind, Decimal amount) = switch (entry.kind) {
      EarningKind.earned => (l10n.entryEarned, entry.ownerAmount),
      EarningKind.reversed => (l10n.entryReversed, entry.ownerAmount),
      EarningKind.owedOnsite => (l10n.entryOwedOnsite, entry.commissionAmount),
      EarningKind.unknown => (entry.kind.wire, entry.ownerAmount),
    };

    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kind, style: text.body),
                const Gap.xs(),
                Text(
                  '${l10n.entryRate(entry.commissionRate.toString())} · '
                  // Entries have no facility, so the default zone is used.
                  '${FacilityTime.dayAndTime(entry.createdAt, FacilityTime.defaultZone, locale)}',
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
              ],
            ),
          ),
          const Gap.md(),
          Text(formatMoney(Money(amount, entry.currency)), style: text.price),
        ],
      ),
    );
  }
}
