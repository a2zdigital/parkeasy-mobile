import 'package:app/app/routes.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/features/booking/state/booking_draft.dart';
import 'package:app/features/booking/state/create_booking_notifier.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// On the review screen: which of the customer's vehicles the booking is
/// for, the default chosen first. Without a vehicle the customer is asked
/// to add one; booking without one is still sent, and the API decides.
class VehiclePickerSection extends ConsumerWidget {
  const VehiclePickerSection({required this.draft, super.key});

  final BookingDraft draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final provider = createBookingProvider(draft);
    final state = ref.watch(provider);
    final vehicles = ref.watch(bookingVehiclesProvider);

    Future<void> add() async {
      final added = await context.push<Vehicle>(Routes.vehiclesAdd);
      ref.invalidate(bookingVehiclesProvider);
      if (added != null) ref.read(provider.notifier).selectVehicle(added.id);
    }

    final addAction = Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextAction(
        label: l10n.vehiclesAdd,
        onPressed: state.isSubmitting ? null : add,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(l10n.reviewYourVehicle),
        ...switch (vehicles) {
          AsyncData(:final value) when value.isEmpty => [
            AppBanner(tone: StatusTone.info, message: l10n.reviewNoVehicle),
            const Gap.sm(),
            SecondaryButton(
              label: l10n.vehiclesAdd,
              onPressed: state.isSubmitting ? null : add,
            ),
          ],
          AsyncData(:final value) => [
            for (final vehicle in value) ...[
              _VehicleOption(
                vehicle: vehicle,
                isSelected: state.chosenVehicle(value)?.id == vehicle.id,
                onTap: state.isSubmitting
                    ? null
                    : () =>
                          ref.read(provider.notifier).selectVehicle(vehicle.id),
              ),
              const Gap.sm(),
            ],
            addAction,
          ],
          AsyncError() => [
            Text(
              l10n.reviewVehiclesFailed,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.actionTryAgain,
                onPressed: () => ref.invalidate(bookingVehiclesProvider),
              ),
            ),
          ],
          _ => [const SkeletonCard()],
        },
      ],
    );
  }
}

class _VehicleOption extends StatelessWidget {
  const _VehicleOption({
    required this.vehicle,
    required this.isSelected,
    required this.onTap,
  });

  final Vehicle vehicle;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    final details = [
      vehicle.nickname,
      vehicle.makeAndModel,
      vehicle.colour,
    ].nonNulls.join(' · ');

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: isSelected,
      child: AppCard(
        selected: isSelected,
        onTap: onTap,
        child: Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: AppSize.icon,
                color: isSelected ? colors.primary : colors.borderControl,
              ),
            ),
            const Gap.md(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vehicle.registrationNumber,
                    style: text.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
