import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_segmented_control.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/walk_in_receipt.dart';
import 'package:app/features/gate/state/walk_in_notifiers.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Checks a walk-in out: how it paid (cash, or UPI straight to the owner),
/// then the receipt with the amount the API worked out.
Future<void> showWalkInCheckOutSheet(
  BuildContext context, {
  required String lotId,
  required Booking booking,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => WalkInCheckOutSheet(lotId: lotId, booking: booking),
);

class WalkInCheckOutSheet extends ConsumerWidget {
  const WalkInCheckOutSheet({
    required this.lotId,
    required this.booking,
    super.key,
  });

  final String lotId;
  final Booking booking;

  static String _failureText(AppLocalizations l10n, ApiException failure) =>
      switch (failure.code) {
        ApiErrorCode.alreadyCheckedOut => l10n.walkInAlreadyOut,
        ApiErrorCode.invalidBookingState => l10n.walkInCannotCheckOut,
        _ => l10n.describe(failure),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final provider = walkInCheckOutProvider((
      lotId: lotId,
      bookingId: booking.id,
    ));
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final receipt = state.receipt;
    final failure = state.failure;
    final plate = booking.vehicle?.registrationNumber ?? booking.reference;

    final children = receipt != null
        ? [WalkInReceiptView(receipt: receipt)]
        : [
            Text(l10n.walkInCheckOutTitle(plate), style: text.h2),
            const Gap.xs(),
            Text(
              l10n.walkInCheckOutIntro,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            const Gap.lg(),
            Text(l10n.walkInPaidBy, style: text.label),
            const Gap.sm(),
            AppSegmentedControl<WalkInPaymentMethod>(
              segments: [
                (WalkInPaymentMethod.cash, l10n.paidByCash),
                (WalkInPaymentMethod.upiToOwner, l10n.walkInUpiToOwner),
              ],
              selected: state.method,
              onChanged: notifier.choose,
            ),
            if (failure != null) ...[
              const Gap.md(),
              AppBanner(
                tone: StatusTone.danger,
                message: _failureText(l10n, failure),
              ),
            ],
            const Gap.lg(),
            if (state.isStale)
              PrimaryButton(
                label: l10n.walkInDone,
                onPressed: () => Navigator.of(context).pop(),
              )
            else
              PrimaryButton(
                label: l10n.walkInCheckOutAction,
                isLoading: state.isSubmitting,
                onPressed: state.isSubmitting ? null : notifier.checkOut,
              ),
          ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...children,
          if (receipt != null) ...[
            const Gap.lg(),
            PrimaryButton(
              label: l10n.walkInDone,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ],
      ),
    );
  }
}

/// What a walk-in paid, for the person at the gate to show or read out:
/// the amount to collect first, then the details.
class WalkInReceiptView extends StatelessWidget {
  const WalkInReceiptView({required this.receipt, super.key});

  final WalkInReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final booking = receipt.booking;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String at(DateTime instant) =>
        FacilityTime.dayAndTime(instant, booking.timezone, locale);
    final method = switch (receipt.method) {
      WalkInPaymentMethod.cash => l10n.paidByCash,
      WalkInPaymentMethod.upiToOwner => l10n.walkInUpiToOwner,
    };

    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.sm),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
            ),
            const Gap.md(),
            Flexible(
              child: Text(value, style: text.body, textAlign: TextAlign.end),
            ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(l10n.walkInReceiptTitle, style: text.h2),
        ),
        const Gap.md(),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                receipt.amount.isZero
                    ? l10n.walkInNothingToCollect
                    : l10n.walkInCollect(method),
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
              Text(formatMoney(receipt.amount), style: text.display),
            ],
          ),
        ),
        const Gap.md(),
        line(l10n.walkInReceiptReference, receipt.reference),
        if (booking.vehicle case final vehicle?)
          line(l10n.walkInReceiptVehicle, vehicle.registrationNumber),
        line(l10n.checkOutConfirmFacility, booking.parkingLot.name),
        if (booking.checkedInAt case final arrived?)
          line(l10n.walkInReceiptIn, at(arrived)),
        if (booking.checkedOutAt case final left?)
          line(l10n.walkInReceiptOut, at(left)),
        line(l10n.walkInReceiptMethod, method),
      ],
    );
  }
}
