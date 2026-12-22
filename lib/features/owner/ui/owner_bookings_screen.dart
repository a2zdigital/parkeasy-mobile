import 'package:app/app/routes.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_filter_chip.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_segmented_control.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/cursor_list_view.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/core/widgets/title_with_status.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/booking/data/models/booking_source.dart';
import 'package:app/features/booking/data/models/booking_status.dart';
import 'package:app/features/booking/ui/booking_status_chip.dart';
import 'package:app/features/owner/state/owner_lists.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class OwnerBookingsScreen extends ConsumerWidget {
  const OwnerBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(ownerBookingsProvider);
    final notifier = ref.read(ownerBookingsProvider.notifier);
    final filter = ref.watch(ownerBookingFilterProvider);
    final reference = ref.watch(ownerBookingReferenceProvider);
    final source = ref.watch(ownerBookingSourceProvider);

    final filters = <(BookingStatus?, String)>[
      (BookingStatus.pendingApproval, l10n.ownerFilterRequests),
      (BookingStatus.confirmed, l10n.ownerFilterConfirmed),
      (BookingStatus.completed, l10n.ownerFilterCompleted),
      (null, l10n.ownerFilterAll),
    ];
    final onRequests =
        reference == null && filter == BookingStatus.pendingApproval;

    return AppScaffold(
      title: l10n.ownerTabBookings,
      scrollable: false,
      body: CursorListView<Booking>(
        state: state,
        onRefresh: notifier.load,
        onLoadMore: notifier.loadMore,
        errorText: (failure) => ownerAccessText(l10n, failure),
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Gap.sm(),
            // At the gate: type the reference the customer shows.
            AppTextField(
              label: l10n.ownerFindReference,
              hintText: l10n.ownerFindReferenceHint,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.search,
              onSubmitted: (value) {
                final reference = value.trim().toUpperCase();
                ref.read(ownerBookingReferenceProvider.notifier).state =
                    reference.isEmpty ? null : reference;
              },
            ),
            if (reference == null) ...[
              const Gap.md(),
              AppSegmentedControl<BookingStatus?>(
                segments: filters,
                selected: filter,
                onChanged: (status) =>
                    ref.read(ownerBookingFilterProvider.notifier).state =
                        status,
              ),
              const Gap.sm(),
              Wrap(
                spacing: AppSpace.sm,
                children: [
                  for (final (value, label) in <(BookingSource?, String)>[
                    (null, l10n.ownerSourceAll),
                    (BookingSource.app, l10n.ownerSourceApp),
                    (BookingSource.walkIn, l10n.ownerSourceWalkIn),
                  ])
                    AppFilterChip(
                      label: label,
                      isSelected: source == value,
                      onPressed: () =>
                          ref.read(ownerBookingSourceProvider.notifier).state =
                              value,
                    ),
                ],
              ),
              const Gap.sm(),
            ],
          ],
        ),
        empty: EmptyState(
          icon: Icons.event_available_outlined,
          title: onRequests
              ? l10n.ownerRequestsEmptyTitle
              : l10n.ownerBookingsEmptyTitle,
          body: onRequests
              ? l10n.ownerRequestsEmptyBody
              : l10n.ownerBookingsEmptyBody,
          // Nothing booked yet usually means a facility is not live yet.
          action: SecondaryButton(
            label: l10n.ownerCheckFacilities,
            onPressed: () => context.go(Routes.ownerFacilities),
          ),
        ),
        itemBuilder: (context, booking) => _OwnerBookingCard(
          booking: booking,
          onTap: () => context.push(Routes.ownerBooking(booking.id)),
        ),
      ),
    );
  }
}

class _OwnerBookingCard extends StatelessWidget {
  const _OwnerBookingCard({required this.booking, required this.onTap});

  final Booking booking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toLanguageTag();

    return Semantics(
      button: true,
      child: AppCard(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TitleWithStatus(
              title: Text(booking.reference, style: text.price),
              status: BookingStatusChip(booking: booking),
            ),
            if (booking.isWalkIn) ...[
              const Gap.xs(),
              StatusChip(
                tone: StatusTone.info,
                icon: Icons.directions_walk,
                label: l10n.bookingWalkInBadge,
              ),
            ],
            const Gap.sm(),
            Text(
              booking.parkingLot.name,
              style: text.body,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const Gap.xs(),
            Text(
              '${FacilityTime.dayAndTime(booking.startAt, booking.timezone, locale)} – '
              '${FacilityTime.time(booking.endAt, booking.timezone, locale)}'
              ' · ${formatMoney(booking.total)}',
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
