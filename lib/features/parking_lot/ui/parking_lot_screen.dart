import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/brand_chrome.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/booking/ui/directions_action.dart';
import 'package:app/features/booking/ui/rate_booking_card.dart';
import 'package:app/features/parking_lot/data/models/booking_mode.dart';
import 'package:app/features/parking_lot/data/models/inventory_pool.dart';
import 'package:app/features/parking_lot/data/models/operating_hour.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:app/features/parking_lot/data/models/rate_type.dart';
import 'package:app/features/parking_lot/state/parking_lot_provider.dart';
import 'package:app/features/parking_lot/ui/facility_extras.dart';
import 'package:app/features/parking_lot/ui/photo_strip.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ParkingLotScreen extends ConsumerWidget {
  const ParkingLotScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final lot = ref.watch(parkingLotProvider(id));

    return lot.when(
      loading: () => const AppScaffold(
        title: '',
        body: Column(
          children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
        ),
      ),
      error: (error, _) => AppScaffold(
        title: '',
        body: Center(
          child: ErrorState(
            failure: error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(parkingLotProvider(id)),
          ),
        ),
      ),
      data: (lot) => AppScaffold(
        title: '',
        // Turn-by-turn to the entry gate, or the facility's pin.
        actions: [
          IconButton(
            tooltip: l10n.directionsAction,
            icon: const Icon(Icons.directions_outlined),
            onPressed: () =>
                navigateToLot(context, ref, lot, vehicleType: null),
          ),
        ],
        hero: PageHero(
          title: lot.name,
          subtitle: '${lot.addressLine}, ${lot.city} ${lot.postalCode}',
        ),
        body: _Details(lot: lot),
        bottom: lot.pools.isEmpty
            ? null
            : PrimaryButton(
                label: l10n.lotChooseTime,
                onPressed: () => context.push(Routes.chooseVehicle(lot.id)),
              ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.lot});

  final ParkingLot lot;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = context.text;
    final description = lot.description;

    final String payment;
    if (lot.acceptsOnlinePayment && lot.acceptsOnsitePayment) {
      payment = l10n.lotPayBoth;
    } else {
      payment = lot.acceptsOnsitePayment
          ? l10n.lotPayOnsite
          : l10n.lotPayOnline;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The name and address are the page's hero.
        if (lot.rating.average case final average?) ...[
          const Gap.xs(),
          Row(
            children: [
              Icon(
                Icons.star_rounded,
                size: AppSize.ratingStar,
                color: colors.warning.solid,
              ),
              const Gap.xs(),
              Flexible(
                child: Text(
                  l10n.ratingSummary(average, lot.rating.count),
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
              ),
            ],
          ),
        ],
        if (lot.photos.isNotEmpty) ...[
          const Gap.md(),
          PhotoStrip(photos: lot.photos),
        ],
        if (description != null && description.isNotEmpty) ...[
          const Gap.md(),
          Text(description, style: text.body),
        ],
        const Gap.lg(),
        AppListGroup(
          children: [
            AppListRow(
              icon: lot.bookingMode == BookingMode.ownerApproval
                  ? Icons.schedule
                  : Icons.bolt_outlined,
              tone: lot.bookingMode == BookingMode.ownerApproval
                  ? colors.warning
                  : colors.success,
              title: lot.bookingMode == BookingMode.ownerApproval
                  ? l10n.lotApprovalNote
                  : l10n.lotInstantNote,
            ),
            AppListRow(icon: Icons.payments_outlined, title: payment),
          ],
        ),
        SectionHeader(l10n.lotRates),
        if (lot.pools.isEmpty)
          Text(
            l10n.lotNoSpaces,
            style: text.body.copyWith(color: colors.textSecondary),
          )
        else
          for (final (index, pool) in lot.pools.indexed) ...[
            if (index > 0) const Gap.md(),
            _PoolCard(pool: pool),
          ],
        if (lot.operatingHours.isNotEmpty) ...[
          SectionHeader(l10n.lotHours),
          _HoursCard(hours: lot.operatingHours),
        ],
        if (lot.amenities.isNotEmpty) ...[
          SectionHeader(l10n.lotAmenities),
          AmenityList(amenities: lot.amenities),
        ],
        if (lot.gates.isNotEmpty) ...[
          SectionHeader(l10n.gatesTitle),
          GateList(gates: lot.gates),
        ],
        SectionHeader(l10n.reviewsTitle),
        _Reviews(lotId: lot.id, count: lot.rating.count),
        const Gap.xl(),
      ],
    );
  }
}

/// The facility's newest reviews: stars, the comment if any, and the date.
class _Reviews extends ConsumerWidget {
  const _Reviews({required this.lotId, required this.count});

  final String lotId;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final reviews = ref.watch(facilityReviewsProvider(lotId));

    return reviews.when(
      loading: () => const SkeletonCard(),
      error: (error, _) => ErrorState(
        failure: error is ApiException
            ? error
            : const ApiException(code: ApiErrorCode.unknown),
        onRetry: () => ref.invalidate(facilityReviewsProvider(lotId)),
      ),
      data: (list) {
        if (list.isEmpty) {
          return Text(
            l10n.reviewsEmpty,
            style: text.body.copyWith(color: colors.textSecondary),
          );
        }
        final dates = MaterialLocalizations.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, review) in list.indexed) ...[
              if (index > 0) const Gap.sm(),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RatingStars(
                          score: review.score,
                          size: AppSize.ratingStarSmall,
                        ),
                        const Spacer(),
                        Text(
                          dates.formatMediumDate(review.createdAt.toLocal()),
                          style: text.bodySmall.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    if (review.comment case final comment?
                        when comment.trim().isNotEmpty) ...[
                      const Gap.xs(),
                      Text(comment, style: text.body),
                    ],
                  ],
                ),
              ),
            ],
            if (count > list.length) ...[
              const Gap.sm(),
              Text(
                l10n.reviewsShowingLatest(list.length, count),
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _PoolCard extends StatelessWidget {
  const _PoolCard({required this.pool});

  final InventoryPool pool;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(pool.vehicleType.name, style: text.h3)),
              Expanded(
                child: Text(
                  l10n.lotSpaces(pool.capacity),
                  textAlign: TextAlign.end,
                  style: text.bodySmall.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          for (final rate in pool.rates) ...[
            const Gap.sm(),
            Text(switch (rate.rateType) {
              RateType.hourly => l10n.pricePerHour(formatMoney(rate.price)),
              RateType.daily => l10n.pricePerDay(formatMoney(rate.price)),
              RateType.unknown => formatMoney(rate.price),
            }, style: text.price),
          ],
        ],
      ),
    );
  }
}

class _HoursCard extends StatelessWidget {
  const _HoursCard({required this.hours});

  final List<OperatingHour> hours;

  static String _describe(
    AppLocalizations l10n,
    OperatingHour day,
    String locale,
  ) {
    final opens = day.opensAt;
    final closes = day.closesAt;
    if (day.isClosed || opens == null || closes == null) return l10n.lotClosed;
    if (opens.startsWith('00:00') && closes.startsWith('24:00')) {
      return l10n.lotOpen24;
    }
    return l10n.lotHoursRange(
      FacilityTime.clock(opens, locale),
      FacilityTime.clock(closes, locale),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final sorted = [...hours]
      ..sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));

    return AppCard(
      child: Column(
        children: [
          for (final (index, day) in sorted.indexed) ...[
            if (index > 0) const Gap.sm(),
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      FacilityTime.weekday(day.dayOfWeek, locale),
                      style: text.bodySmall,
                    ),
                  ),
                  // Wraps with large text instead of running off the card.
                  Expanded(
                    flex: 2,
                    child: Text(
                      _describe(l10n, day, locale),
                      textAlign: TextAlign.end,
                      style: text.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
