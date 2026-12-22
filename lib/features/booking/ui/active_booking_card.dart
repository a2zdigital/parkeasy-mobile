import 'dart:async';

import 'package:app/app/routes.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/countdown_builder.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/booking/data/models/booking_status.dart';
import 'package:app/features/booking/state/active_bookings_notifier.dart';
import 'package:app/features/booking/state/booking_directions.dart';
import 'package:app/features/booking/ui/directions_action.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The customer's most urgent booking, pinned over Explore like a live
/// order bar: pay before the hold runs out, the code and the way there
/// before it starts, the time left while parked. Draws nothing when there
/// is no active booking.
///
/// Read when shown, again when the app comes back to the front, and every
/// [refreshEvery] while Explore is the visible tab and the app is in front.
class ActiveBookingCard extends ConsumerStatefulWidget {
  const ActiveBookingCard({super.key});

  static const Duration refreshEvery = Duration(seconds: 60);

  @override
  ConsumerState<ActiveBookingCard> createState() => _ActiveBookingCardState();
}

class _ActiveBookingCardState extends ConsumerState<ActiveBookingCard> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _inFront = true;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _inFront = true;
        _refresh();
      },
      onHide: () => _inFront = false,
    );
    _timer = Timer.periodic(ActiveBookingCard.refreshEvery, (_) {
      // Explore kept alive behind another tab has its tickers off: no
      // requests for a card nobody sees.
      if (_inFront && _visible && mounted) {
        _refresh();
      }
    });
  }

  void _refresh() => ref.read(activeBookingsProvider.notifier).refresh();

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _visible = TickerMode.of(context);
    final active = ref.watch(activeBookingsProvider);
    if (active.isEmpty) return const SizedBox.shrink();
    return ActiveBookingTile(booking: active.first, more: active.length - 1);
  }
}

/// One active booking, with [more] others behind a link to Bookings.
class ActiveBookingTile extends ConsumerWidget {
  const ActiveBookingTile({required this.booking, this.more = 0, super.key});

  final Booking booking;
  final int more;

  static String duration(AppLocalizations l10n, Duration left) {
    final minutes = (left.inSeconds / 60).ceil();
    if (minutes < 60) return l10n.durationMinutes(minutes < 1 ? 1 : minutes);
    return l10n.durationHoursMinutes(minutes ~/ 60, minutes % 60);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final now = ref.watch(clockProvider)();
    String at(DateTime instant) =>
        FacilityTime.time(instant, booking.timezone, locale);

    final leaving = isLeaving(booking);
    final directions = SecondaryButton(
      label: l10n.directionsAction,
      onPressed: () => navigateToLotById(
        context,
        ref,
        booking.parkingLot.id,
        vehicleType: booking.vehicleType,
        leaving: leaving,
      ),
    );

    final (
      StatusTone tone,
      IconData icon,
      Widget headline,
      Widget? detail,
      Widget action,
    ) = switch (booking.status) {
      BookingStatus.awaitingPayment => (
        StatusTone.warning,
        Icons.timer_outlined,
        Text(l10n.activePayBy(at(booking.paymentDeadlineAt!))),
        CountdownBuilder(
          deadline: booking.paymentDeadlineAt!,
          builder: (context, seconds) => Text(
            l10n.activePayLeft(
              '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
            ),
          ),
        ),
        PrimaryButton(
          label: l10n.activePayAction,
          onPressed: () => context.go(Routes.pay(booking.id)),
        ),
      ),
      _ when leaving => (
        StatusTone.success,
        Icons.local_parking,
        Text(
          l10n.activeParkedSince(
            at(booking.checkedInAt ?? booking.startAt),
            at(booking.endAt),
          ),
        ),
        Text(
          booking.endAt.isAfter(now)
              ? l10n.activeTimeLeft(
                  duration(l10n, booking.endAt.difference(now)),
                )
              : l10n.activeOverTime,
        ),
        directions,
      ),
      _ => (
        StatusTone.info,
        Icons.event_available_outlined,
        Text(
          booking.startAt.isAfter(now)
              ? (booking.startAt.difference(now) <= const Duration(hours: 1)
                    ? l10n.activeStartsIn(
                        (booking.startAt.difference(now).inSeconds / 60).ceil(),
                      )
                    : l10n.activeStartsAt(at(booking.startAt)))
              : l10n.activeStarted(at(booking.startAt)),
        ),
        switch (booking.checkInCode) {
          final code? => Text(
            l10n.activeCode(code),
            style: text.h3.copyWith(letterSpacing: 2),
          ),
          null => null,
        },
        directions,
      ),
    };
    final toneColors = colors.tone(tone);

    return Semantics(
      container: true,
      label: l10n.activeCardLabel(booking.parkingLot.name),
      child: AppCard(
        onTap: () => context.go(Routes.booking(booking.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: toneColors.container,
                    borderRadius: AppRadius.smallAll,
                  ),
                  child: SizedBox.square(
                    dimension: AppSize.iconTile,
                    child: Icon(
                      icon,
                      size: AppSize.iconSmall,
                      color: toneColors.strong,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        booking.parkingLot.name,
                        style: text.body.copyWith(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      DefaultTextStyle.merge(
                        style: text.bodySmall.copyWith(
                          color: toneColors.strong,
                          fontWeight: FontWeight.w600,
                        ),
                        child: headline,
                      ),
                      if (detail != null)
                        DefaultTextStyle.merge(
                          style: text.bodySmall.copyWith(
                            color: colors.textSecondary,
                          ),
                          child: detail,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            action,
            if (more > 0)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextAction(
                  label: l10n.activeMore(more),
                  onPressed: () => context.go(Routes.bookings),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
