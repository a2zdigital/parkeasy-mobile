import 'package:app/app/routes.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/cursor_list_view.dart';
import 'package:app/core/widgets/screen_intro.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/core/widgets/title_with_status.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/state/owner_lists.dart';
import 'package:app/features/owner/ui/facility_standing.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The owner's facilities and where each stands in review.
class OwnerFacilitiesScreen extends ConsumerWidget {
  const OwnerFacilitiesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(ownerFacilitiesProvider);
    final notifier = ref.read(ownerFacilitiesProvider.notifier);
    final now = ref.watch(clockProvider)();
    final locale = Localizations.localeOf(context).toLanguageTag();

    return AppScaffold(
      title: l10n.ownerTabFacilities,
      actions: [
        IconButton(
          tooltip: l10n.facilityAdd,
          icon: const Icon(Icons.add),
          onPressed: () => context.push(Routes.ownerFacilityNew),
        ),
      ],
      scrollable: false,
      body: CursorListView<OwnerParkingLot>(
        state: state,
        onRefresh: notifier.load,
        onLoadMore: notifier.loadMore,
        errorText: (failure) => ownerAccessText(l10n, failure),
        empty: EmptyState(
          icon: Icons.local_parking_outlined,
          title: l10n.facilitiesEmptyTitle,
          body: l10n.facilitiesEmptyBody,
          action: SecondaryButton(
            label: l10n.facilityAdd,
            onPressed: () => context.push(Routes.ownerFacilityNew),
          ),
        ),
        itemBuilder: (context, facility) {
          final (label, tone) = facilityStatusChip(l10n, facility);
          final line = facilityStatusLine(
            l10n,
            facility,
            now: now,
            locale: locale,
          );
          final spaces = facility.lot.pools.fold<int>(
            0,
            (sum, pool) => sum + pool.capacity,
          );

          return AppCard(
            onTap: () => context.push(Routes.ownerFacility(facility.lot.id)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppIconTile(icon: Icons.local_parking),
                const Gap.md(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TitleWithStatus(
                        title: Text(
                          facility.lot.name,
                          style: context.text.h3,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        status: StatusChip(tone: tone, label: label),
                      ),
                      const Gap.xs(),
                      Text(
                        '${facility.lot.addressLine} · ${l10n.lotSpaces(spaces)}',
                        style: context.text.bodySmall.copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                      if (line != null) ...[
                        const Gap.sm(),
                        Text(line, style: context.text.bodySmall),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
