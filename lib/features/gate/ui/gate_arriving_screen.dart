import 'dart:async';

import 'package:app/core/api/api_exception.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/cursor_list_view.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/data/guard_session.dart';
import 'package:app/features/gate/state/gate_desk.dart';
import 'package:app/features/gate/state/gate_lists.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/features/gate/ui/gate_error_text.dart';
import 'package:app/features/gate/ui/gate_facility_chip.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Gate mode's Arriving tab: confirmed bookings starting in the next two
/// hours, soonest first, each checked in by its plate once the attendant
/// has matched it to the car. For when a QR code won't scan.
class GateArrivingScreen extends ConsumerStatefulWidget {
  const GateArrivingScreen({super.key});

  @override
  ConsumerState<GateArrivingScreen> createState() => _GateArrivingScreenState();
}

class _GateArrivingScreenState extends ConsumerState<GateArrivingScreen> {
  String? _busyId;

  void _say(String message) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _checkIn(Booking booking) async {
    final plate = booking.vehicle?.registrationNumber;
    if (plate == null || _busyId != null) return;
    final l10n = context.l10n;
    // The plate on the car must be the booked one (the API checks it too).
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ConfirmPlateSheet(plate: plate),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyId = booking.id);
    try {
      await ref
          .read(gateDeskProvider)
          .checkIn(
            GateCredential.vehicle(
              PlateNumbers.normalise(plate),
              bookingId: booking.id,
            ),
          );
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      _say(l10n.arrivingCheckedIn(plate));
    } on ApiException catch (failure) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      _say(gateErrorText(l10n, failure, out: false, byVehicle: true));
      ref.invalidate(arrivingListProvider);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final facility = ref.watch(currentGateFacilityProvider);
    final list = ref.watch(arrivingListProvider);

    return AppScaffold(
      title: l10n.attendantTabArriving,
      actions: const [GateFacilityChip()],
      scrollable: false,
      body: facility == null
          ? const SizedBox.shrink()
          : !ref.watch(gateAccessProvider).seeArriving
          ? EmptyState(
              icon: Icons.lock_outline,
              title: l10n.guardNoAccessTitle,
              body: l10n.guardNoAccessBody,
            )
          : CursorListView<Booking>(
              state: list,
              onRefresh: ref.read(arrivingListProvider.notifier).load,
              onLoadMore: ref.read(arrivingListProvider.notifier).loadMore,
              header: Text(
                l10n.arrivingIntro,
                style: context.text.bodySmall.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
              empty: EmptyState(
                icon: Icons.schedule,
                title: l10n.arrivingEmptyTitle,
                body: l10n.arrivingEmptyBody,
              ),
              itemBuilder: (context, booking) => _ArrivingRow(
                booking: booking,
                isBusy: _busyId == booking.id,
                onCheckIn: () => _checkIn(booking),
              ),
            ),
    );
  }
}

class _ArrivingRow extends StatelessWidget {
  const _ArrivingRow({
    required this.booking,
    required this.isBusy,
    required this.onCheckIn,
  });

  final Booking booking;
  final bool isBusy;
  final VoidCallback onCheckIn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final plate = booking.vehicle?.registrationNumber;
    final paid = booking.bookingPaymentStatus == 'paid_online';

    Widget line(String value) => Text(
      value,
      style: text.bodySmall.copyWith(color: colors.textSecondary),
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(plate ?? booking.reference, style: text.h2),
                    ),
                    StatusChip(
                      tone: paid ? StatusTone.success : StatusTone.warning,
                      label: paid ? l10n.gatePaidOnline : l10n.gatePayAtExit,
                    ),
                  ],
                ),
                const Gap.xs(),
                Text(
                  l10n.gateChooseBookingTimes(
                    FacilityTime.time(
                      booking.startAt,
                      booking.timezone,
                      locale,
                    ),
                    FacilityTime.time(booking.endAt, booking.timezone, locale),
                  ),
                  style: text.body,
                ),
                if (booking.customerFirstName case final name?)
                  line(l10n.gateCustomerName(name)),
                if (booking.vehicle?.description case final description?)
                  line(description),
                if (plate == null) line(l10n.insideNeedsCode),
              ],
            ),
          ),
          if (plate != null) ...[
            const Gap.sm(),
            SecondaryButton(
              label: l10n.gateCheckIn,
              isLoading: isBusy,
              onPressed: onCheckIn,
            ),
          ],
        ],
      ),
    );
  }
}

class _ConfirmPlateSheet extends StatelessWidget {
  const _ConfirmPlateSheet({required this.plate});

  final String plate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSize.screenPadding,
          0,
          AppSize.screenPadding,
          AppSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.arrivingConfirmTitle(plate), style: text.h2),
            const Gap.sm(),
            Text(
              l10n.arrivingConfirmBody(plate),
              style: text.body.copyWith(color: context.colors.textSecondary),
            ),
            const Gap.lg(),
            PrimaryButton(
              label: l10n.arrivingConfirmAction,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const Gap.sm(),
            TextAction(
              label: l10n.actionCancel,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
