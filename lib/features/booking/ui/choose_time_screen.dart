import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/booking/state/booking_draft.dart';
import 'package:app/features/booking/state/booking_vehicle.dart';
import 'package:app/features/booking/state/choose_time_notifier.dart';
import 'package:app/features/booking/ui/bay_picker.dart';
import 'package:app/features/booking/ui/price_breakdown.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The bay the customer picked on this facility's choose-time screen, by
/// ID; null for "any free bay". Forgotten when the screen closes.
final chosenBayProvider = StateProvider.autoDispose.family<String?, String>(
  (ref, lotId) => null,
);

/// The second step of booking: the window, priced for the vehicle chosen
/// first. Its type is fixed by the vehicle; "Change" goes back to it.
class ChooseTimeScreen extends ConsumerWidget {
  const ChooseTimeScreen({
    required this.lotId,
    required this.vehicle,
    super.key,
  });

  final String lotId;
  final Vehicle vehicle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final args = (lotId: lotId, vehicleType: bookingVehicleType(vehicle) ?? '');
    final state = ref.watch(chooseTimeProvider(args));

    return state.when(
      loading: () => AppScaffold(
        title: l10n.timeTitle,
        body: const Column(
          children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
        ),
      ),
      error: (error, _) => AppScaffold(
        title: l10n.timeTitle,
        body: Center(
          child: ErrorState(
            failure: error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(chooseTimeProvider(args)),
          ),
        ),
      ),
      data: (state) {
        final pricing = state.pricing;
        // A chosen bay counts only while it is still free for this window.
        final chosenId = ref.watch(chosenBayProvider(lotId));
        final bays = pricing is Priced ? pricing.availability.bays : null;
        final bay = bays
            ?.where((b) => b.id == chosenId && b.available)
            .firstOrNull;
        // Continue is offered only for a window the API priced and has
        // space for; otherwise the screen explains why not.
        final draft = pricing is Priced && pricing.availability.isAvailable
            ? BookingDraft(
                lot: state.lot,
                vehicle: vehicle,
                vehicleType: state.vehicleType,
                startAt: state.startAt,
                endAt: state.endAt,
                quote: pricing.quote,
                bay: bay,
              )
            : null;

        return AppScaffold(
          title: l10n.timeTitle,
          body: _Form(
            state: state,
            vehicle: vehicle,
            notifier: ref.read(chooseTimeProvider(args).notifier),
            chosenBayId: bay?.id,
            onChooseBay: (id) =>
                ref.read(chosenBayProvider(lotId).notifier).state = id,
          ),
          bottom: draft == null
              ? null
              : PrimaryButton(
                  label: l10n.timeContinue,
                  onPressed: () =>
                      context.push(Routes.review(lotId), extra: draft),
                ),
        );
      },
    );
  }
}

class _Form extends StatelessWidget {
  const _Form({
    required this.state,
    required this.vehicle,
    required this.notifier,
    required this.chosenBayId,
    required this.onChooseBay,
  });

  final ChooseTimeState state;
  final Vehicle vehicle;
  final ChooseTimeNotifier notifier;
  final String? chosenBayId;
  final ValueChanged<String?> onChooseBay;

  /// Opens the date picker, then the time picker, working in the
  /// facility's clock, and returns the chosen instant in UTC.
  Future<DateTime?> _pick(BuildContext context, DateTime current) async {
    final zone = state.lot.timezone;
    final wall = FacilityTime.toWall(current, zone);
    final today = FacilityTime.toWall(DateTime.now(), zone);

    final date = await showDatePicker(
      context: context,
      initialDate: wall,
      firstDate: DateTime.utc(today.year, today.month, today.day),
      lastDate: today.add(const Duration(days: 90)),
    );
    if (date == null || !context.mounted) return null;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: wall.hour, minute: wall.minute),
    );
    if (time == null) return null;

    return FacilityTime.fromWall(
      DateTime.utc(date.year, date.month, date.day, time.hour, time.minute),
      zone,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final lot = state.lot;
    final locale = Localizations.localeOf(context).toLanguageTag();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Gap.md(),
        Text(lot.name, style: text.h3),
        const Gap.lg(),
        _ChosenVehicle(vehicle: vehicle, lot: lot),
        const Gap.lg(),
        _TimeRow(
          label: l10n.timeArrive,
          value: FacilityTime.dayAndTime(state.startAt, lot.timezone, locale),
          onTap: () async {
            final picked = await _pick(context, state.startAt);
            if (picked != null) notifier.setStart(picked);
          },
        ),
        const Gap.md(),
        _TimeRow(
          label: l10n.timeLeave,
          value: FacilityTime.dayAndTime(state.endAt, lot.timezone, locale),
          onTap: () async {
            final picked = await _pick(context, state.endAt);
            if (picked != null) notifier.setEnd(picked);
          },
        ),
        const Gap.sm(),
        Text(
          l10n.timeZoneNote(FacilityTime.label(lot.timezone)),
          style: text.label.copyWith(color: colors.textSecondary),
        ),
        const Gap.xl(),
        _PricingView(pricing: state.pricing, onRetry: notifier.retry),
        if (state.pricing case Priced(:final availability)
            when availability.isAvailable &&
                (availability.bays?.isNotEmpty ?? false)) ...[
          const Gap.xl(),
          BayPicker(
            bays: availability.bays!,
            chosenId: chosenBayId,
            onChoose: onChooseBay,
          ),
        ],
        const Gap.xl(),
      ],
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;

    return Semantics(
      button: true,
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: text.label.copyWith(color: colors.textSecondary),
                  ),
                  const Gap.xs(),
                  Text(value, style: text.body),
                ],
              ),
            ),
            ExcludeSemantics(
              child: Icon(
                Icons.edit_calendar_outlined,
                size: AppSize.icon,
                color: colors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PricingView extends StatelessWidget {
  const _PricingView({required this.pricing, required this.onRetry});

  final Pricing pricing;
  final VoidCallback onRetry;

  /// The reasons a window cannot be booked, in the app's words. Anything
  /// else is a failure to reach the API and offers a retry.
  static String? _reason(AppLocalizations l10n, ApiException failure) =>
      switch (failure.code) {
        ApiErrorCode.outsideOperatingHours => l10n.errOutsideHours,
        ApiErrorCode.invalidBookingWindow ||
        ApiErrorCode.validationFailed => l10n.errInvalidWindow,
        ApiErrorCode.vehicleTypeNotSupported => l10n.errVehicleNotSupported,
        ApiErrorCode.parkingLotNotBookable ||
        ApiErrorCode.notFound => l10n.errNotBookable,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    switch (pricing) {
      case PricingLoading():
        return Semantics(label: l10n.timeChecking, child: const SkeletonCard());

      case PricingFailed(:final failure):
        final reason = _reason(l10n, failure);
        if (reason != null) {
          return AppBanner(tone: StatusTone.warning, message: reason);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppBanner(tone: StatusTone.danger, message: l10n.describe(failure)),
            const Gap.sm(),
            SecondaryButton(label: l10n.actionTryAgain, onPressed: onRetry),
          ],
        );

      case Priced(:final quote, :final availability):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: availability.isAvailable
                  ? StatusChip(
                      tone: StatusTone.available,
                      icon: Icons.local_parking_outlined,
                      label:
                          '${l10n.timeAvailable} · ${l10n.timeSpacesLeft(availability.spacesLeft)}',
                    )
                  : StatusChip(
                      tone: StatusTone.danger,
                      icon: Icons.block_outlined,
                      label: l10n.timeFull,
                    ),
            ),
            const Gap.md(),
            PriceBreakdown(
              lines: quote.lines,
              total: quote.total,
              charges: quote.charges,
            ),
          ],
        );
    }
  }
}

/// The vehicle chosen first, and the way back to change it. The booking's
/// vehicle type is the vehicle's; there is no separate choice of type.
class _ChosenVehicle extends StatelessWidget {
  const _ChosenVehicle({required this.vehicle, required this.lot});

  final Vehicle vehicle;
  final ParkingLot lot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final type = bookingVehicleType(vehicle);
    final typeName = lot.pools
        .where((p) => p.vehicleType.code == type)
        .map((p) => p.vehicleType.name)
        .firstOrNull;

    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.timeVehicle,
                    style: text.label.copyWith(color: colors.textSecondary),
                  ),
                  const Gap.xs(),
                  Text(
                    [vehicle.registrationNumber, ?typeName].join(' · '),
                    style: text.body,
                  ),
                ],
              ),
            ),
          ),
          TextAction(
            label: l10n.bookVehicleChange,
            onPressed: () => context.pop(),
          ),
        ],
      ),
    );
  }
}
