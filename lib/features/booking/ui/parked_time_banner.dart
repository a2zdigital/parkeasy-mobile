import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/countdown_builder.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// While parked, a calm count of the time left: first until the booked end
/// (mentioning the free minutes after it), then the free minutes left. Once
/// those are over the booking's own extra-time line takes over. The times
/// come from the server; this only counts down to them.
class ParkedTimeBanner extends ConsumerWidget {
  const ParkedTimeBanner({required this.booking, super.key});

  final Booking booking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final freeUntil = booking.freeTimeUntil;
    if (freeUntil == null) return const SizedBox.shrink();

    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toLanguageTag();
    String at(DateTime instant) =>
        FacilityTime.time(instant, booking.timezone, locale);
    final now = ref.watch(clockProvider)();
    final freeMinutes = freeUntil.difference(booking.endAt).inMinutes;

    Widget banner(String message, {StatusTone tone = StatusTone.info}) =>
        AppBanner(tone: tone, icon: Icons.schedule_outlined, message: message);

    if (now.isBefore(booking.endAt)) {
      return CountdownBuilder(
        deadline: booking.endAt,
        builder: (context, seconds) {
          final left = _duration(l10n, seconds);
          return banner(
            freeMinutes > 0
                ? l10n.parkedTimeLeft(left, at(booking.endAt), freeMinutes)
                : l10n.parkedTimeLeftNoFree(left, at(booking.endAt)),
          );
        },
      );
    }

    if (now.isBefore(freeUntil)) {
      return CountdownBuilder(
        deadline: freeUntil,
        builder: (context, seconds) => banner(
          l10n.parkedFreeTimeLeft(_duration(l10n, seconds), at(freeUntil)),
        ),
      );
    }

    // The extra charge itself is shown from the booking once the server
    // prices it; until then, say plainly what happens next.
    if (booking.overstay != null) return const SizedBox.shrink();
    return banner(l10n.parkedFreeTimeOver);
  }

  static String _duration(AppLocalizations l10n, int seconds) {
    final minutes = (seconds / 60).ceil();
    if (seconds < 60) return l10n.durationUnderMinute;
    if (minutes < 60) return l10n.durationMinutes(minutes);
    return l10n.durationHoursMinutes(minutes ~/ 60, minutes % 60);
  }
}
