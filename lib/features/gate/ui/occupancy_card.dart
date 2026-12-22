import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/gate/data/occupancy.dart';
import 'package:app/features/gate/state/walk_in_notifiers.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How full a facility is now: free spaces, parked (app and walk-in),
/// arriving soon, and capacity, in total and per vehicle type. The numbers
/// are the API's; Refresh, pull to refresh and every walk-in in or out
/// read them again.
class OccupancyCard extends ConsumerWidget {
  const OccupancyCard({required this.lotId, super.key});

  final String lotId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final occupancy = ref.watch(occupancyProvider(lotId));
    final value = occupancy.valueOrNull;
    final locale = Localizations.localeOf(context).toLanguageTag();

    final Widget body;
    if (occupancy case AsyncError(:final error) when value == null) {
      body = ErrorState(
        failure: error is ApiException
            ? error
            : const ApiException(code: ApiErrorCode.unknown),
        onRetry: () => ref.invalidate(occupancyProvider(lotId)),
      );
    } else if (value == null) {
      body = const Column(
        children: [
          Skeleton(height: AppSize.listRowMinHeight),
          Gap.sm(),
          Skeleton(height: AppSize.listRowMinHeight),
        ],
      );
    } else {
      body = _Counts(occupancy: value, locale: locale);
    }

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(l10n.occupancyTitle, style: text.h3),
                ),
              ),
              if (occupancy.isLoading && value != null)
                const SizedBox.square(
                  dimension: AppSize.spinnerSmall,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  tooltip: l10n.occupancyRefresh,
                  icon: Icon(Icons.refresh, color: colors.textSecondary),
                  onPressed: () => ref.invalidate(occupancyProvider(lotId)),
                ),
            ],
          ),
          const Gap.sm(),
          body,
        ],
      ),
    );
  }
}

class _Counts extends StatelessWidget {
  const _Counts({required this.occupancy, required this.locale});

  final Occupancy occupancy;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final total = occupancy.total;
    final secondary = text.bodySmall.copyWith(color: colors.textSecondary);
    final asOf = occupancy.asOf;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: l10n.occupancyFreeNow,
                value: '${total.freeNow}',
                tone: total.isFull ? StatusTone.danger : StatusTone.success,
                note: total.isFull ? l10n.occupancyFull : null,
              ),
            ),
            const Gap.sm(),
            Expanded(
              child: _Stat(
                label: l10n.occupancyParked,
                value: '${total.parkedNow}',
                note: l10n.occupancyParkedSplit(
                  total.parkedApp,
                  total.parkedWalkIn,
                ),
              ),
            ),
          ],
        ),
        const Gap.sm(),
        Row(
          children: [
            Expanded(
              child: _Stat(
                label: l10n.occupancyArriving(occupancy.upcomingHours),
                value: '${total.bookedUpcoming}',
              ),
            ),
            const Gap.sm(),
            Expanded(
              child: _Stat(
                label: l10n.occupancyCapacity,
                value: '${total.capacity}',
              ),
            ),
          ],
        ),
        if (occupancy.pools.length > 1 ||
            (occupancy.pools.length == 1 &&
                occupancy.pools.single.vehicleType.name.isNotEmpty)) ...[
          const Gap.md(),
          for (final pool in occupancy.pools)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        pool.vehicleType.name,
                        style: text.body.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Gap.md(),
                    Expanded(
                      flex: 2,
                      child: Text(
                        l10n.occupancyPoolLine(
                          pool.counts.freeNow,
                          pool.counts.capacity,
                          pool.counts.parkedNow,
                          pool.counts.bookedUpcoming,
                        ),
                        textAlign: TextAlign.end,
                        style: text.bodySmall.copyWith(
                          color: pool.counts.isFull
                              ? colors.danger.strong
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
        if (asOf != null)
          Text(
            l10n.occupancyAsOf(
              TimeOfDay.fromDateTime(asOf.toLocal()).format(context),
            ),
            style: secondary,
          ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.note, this.tone});

  final String label;
  final String value;
  final String? note;
  final StatusTone? tone;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final tone = this.tone;
    final toned = tone == null ? null : colors.tone(tone);
    final note = this.note;

    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: toned?.container ?? colors.surfaceSubtle,
          borderRadius: AppRadius.controlAll,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: text.bodySmall.copyWith(
                color: toned?.strong ?? colors.textSecondary,
              ),
            ),
            Text(
              value,
              style: text.h2.copyWith(
                color: toned?.strong ?? colors.textPrimary,
              ),
            ),
            if (note != null)
              Text(
                note,
                style: text.bodySmall.copyWith(
                  color: toned?.strong ?? colors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
