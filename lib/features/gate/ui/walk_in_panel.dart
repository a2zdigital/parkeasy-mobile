import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/state/walk_in_notifiers.dart';
import 'package:app/features/gate/ui/occupancy_card.dart';
import 'package:app/features/gate/ui/park_walk_in_sheet.dart';
import 'package:app/features/gate/ui/walk_in_check_out_sheet.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Reads a facility's occupancy and its parked walk-ins again, for pull to
/// refresh on the screens that show [WalkInPanel].
void refreshWalkIns(WidgetRef ref, String lotId) => ref
  ..invalidate(occupancyProvider(lotId))
  ..invalidate(parkedWalkInsProvider(lotId));

/// Opens "Park a walk-in" and, once parked, says so.
Future<void> parkWalkIn(BuildContext context, String lotId) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final parkedText = context.l10n.walkInParked;
  final booking = await showParkWalkInSheet(context, lotId);
  if (booking == null) return;
  final plate = booking.vehicle?.registrationNumber ?? booking.reference;
  messenger?.showSnackBar(SnackBar(content: Text(parkedText(plate))));
}

/// The gate's view of one facility, for the owner and its attendants: how
/// full it is, "Park a walk-in", and the walk-ins parked now with how long
/// each has been in and Check out.
class WalkInPanel extends ConsumerWidget {
  const WalkInPanel({required this.lotId, super.key});

  final String lotId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final parked = ref.watch(parkedWalkInsProvider(lotId));
    final list = parked.valueOrNull;
    final now = ref.watch(clockProvider)();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OccupancyCard(lotId: lotId),
        const Gap.md(),
        PrimaryButton(
          label: l10n.walkInParkAction,
          onPressed: () => parkWalkIn(context, lotId),
        ),
        SectionHeader(
          list == null
              ? l10n.walkInParkedTitle
              : l10n.walkInParkedTitleCount(list.items.length),
        ),
        if (parked case AsyncError(:final error) when list == null)
          ErrorState(
            failure: error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(parkedWalkInsProvider(lotId)),
          )
        else if (list == null)
          const SkeletonCard()
        else if (list.items.isEmpty)
          Text(
            l10n.walkInParkedEmpty,
            style: text.body.copyWith(color: colors.textSecondary),
          )
        else ...[
          for (final (index, booking) in list.items.indexed) ...[
            if (index > 0) const Gap.sm(),
            _ParkedRow(
              booking: booking,
              now: now,
              onCheckOut: () => showWalkInCheckOutSheet(
                context,
                lotId: lotId,
                booking: booking,
              ),
            ),
          ],
          if (list.loadMoreFailure case final failure?)
            Text(
              l10n.describe(failure),
              style: text.bodySmall.copyWith(color: colors.danger.strong),
            ),
          if (list.hasMore)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.walkInShowMore,
                onPressed: list.isLoadingMore
                    ? null
                    : ref.read(parkedWalkInsProvider(lotId).notifier).loadMore,
              ),
            ),
        ],
      ],
    );
  }
}

/// How long a walk-in has been in, such as "45 min" or "2 h 10 min".
String parkedForText(AppLocalizations l10n, Duration duration) {
  final minutes = duration.isNegative ? 0 : duration.inMinutes;
  return minutes < 60
      ? l10n.walkInParkedMinutes(minutes)
      : l10n.walkInParkedHours(minutes ~/ 60, minutes % 60);
}

class _ParkedRow extends StatelessWidget {
  const _ParkedRow({
    required this.booking,
    required this.now,
    required this.onCheckOut,
  });

  final Booking booking;
  final DateTime now;
  final VoidCallback onCheckOut;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final since = booking.checkedInAt ?? booking.startAt;
    final plate = booking.vehicle?.registrationNumber ?? booking.reference;
    final note = booking.walkInNote;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plate, style: text.price),
                Text(
                  l10n.walkInParkedFor(
                    parkedForText(l10n, now.toUtc().difference(since)),
                  ),
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
                if (note != null && note.isNotEmpty)
                  Text(
                    note,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
              ],
            ),
          ),
          const Gap.sm(),
          SecondaryButton(
            label: l10n.walkInCheckOutShort,
            onPressed: onCheckOut,
          ),
        ],
      ),
    );
  }
}
