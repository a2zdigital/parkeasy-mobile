import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/booking/state/booking_vehicle.dart';
import 'package:app/features/booking/state/create_booking_notifier.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:app/features/parking_lot/state/parking_lot_provider.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/ui/vehicle_trust.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The first step of booking: which of the customer's vehicles. The
/// booking's vehicle type comes from it, so a vehicle the facility cannot
/// take is refused here, before any time is chosen.
class ChooseVehicleScreen extends ConsumerStatefulWidget {
  const ChooseVehicleScreen({required this.lotId, super.key});

  final String lotId;

  @override
  ConsumerState<ChooseVehicleScreen> createState() =>
      _ChooseVehicleScreenState();
}

class _ChooseVehicleScreenState extends ConsumerState<ChooseVehicleScreen> {
  String? _chosenId;

  /// The pool-type name for a vehicle that the facility does not take.
  static String typeNotTaken(AppLocalizations l10n, Vehicle vehicle) =>
      switch (bookingVehicleType(vehicle)) {
        BookingVehicleType.twoWheeler => l10n.bookVehicleNoTwoWheelers,
        BookingVehicleType.car => l10n.bookVehicleNoCars,
        BookingVehicleType.threeWheeler => l10n.bookVehicleNoThreeWheelers,
        _ => l10n.bookVehicleNoType,
      };

  static String reasonText(
    AppLocalizations l10n,
    Vehicle vehicle,
    VehicleIneligibility reason,
  ) => switch (reason) {
    VehicleIneligibility.blocked => l10n.bookVehicleBlocked,
    VehicleIneligibility.suspended => l10n.bookVehicleSuspended,
    VehicleIneligibility.rcNotVerified => l10n.bookVehicleRcNotVerified,
    VehicleIneligibility.relationshipRequired => l10n.bookVehicleRelationship,
    VehicleIneligibility.typeUnknown => l10n.bookVehicleTypeUnknown,
    VehicleIneligibility.typeNotTaken => typeNotTaken(l10n, vehicle),
  };

  Future<void> _open(String route) async {
    await context.push<Object?>(route);
    ref.invalidate(bookingVehiclesProvider);
  }

  Future<void> _add() async {
    final added = await context.push<Vehicle>(Routes.vehiclesAdd);
    ref.invalidate(bookingVehiclesProvider);
    if (added != null && mounted) setState(() => _chosenId = added.id);
  }

  /// The next step for a vehicle that cannot be chosen, if there is one.
  TextAction? _action(
    AppLocalizations l10n,
    Vehicle vehicle,
    VehicleIneligibility reason,
  ) => switch (reason) {
    VehicleIneligibility.relationshipRequired => TextAction(
      label: l10n.reviewConfirmVehicle,
      onPressed: () async {
        await _open(Routes.vehicleConfirm(vehicle.id));
        if (mounted) setState(() => _chosenId = vehicle.id);
      },
    ),
    VehicleIneligibility.blocked ||
    VehicleIneligibility.suspended ||
    VehicleIneligibility.rcNotVerified ||
    VehicleIneligibility.typeUnknown => TextAction(
      label: l10n.reviewManageVehicles,
      onPressed: () => _open(Routes.vehicles),
    ),
    VehicleIneligibility.typeNotTaken => null,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lot = ref.watch(parkingLotProvider(widget.lotId));
    final vehicles = ref.watch(bookingVehiclesProvider);

    final failure = lot.error ?? vehicles.error;
    if (failure != null && !(lot.hasValue && vehicles.hasValue)) {
      return AppScaffold(
        title: l10n.bookVehicleTitle,
        body: Center(
          child: ErrorState(
            failure: failure is ApiException
                ? failure
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () {
              ref
                ..invalidate(parkingLotProvider(widget.lotId))
                ..invalidate(bookingVehiclesProvider);
            },
          ),
        ),
      );
    }

    final (lotValue, list) = (lot.valueOrNull, vehicles.valueOrNull);
    if (lotValue == null || list == null) {
      return AppScaffold(
        title: l10n.bookVehicleTitle,
        body: const Column(
          children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
        ),
      );
    }

    // A choice counts only while that vehicle can still book here; with
    // exactly one that can, it is chosen already.
    final chosen =
        list
            .where(
              (v) =>
                  v.id == _chosenId &&
                  vehicleIneligibility(v, lotValue) == null,
            )
            .firstOrNull ??
        preselectedVehicle(list, lotValue);

    return AppScaffold(
      title: l10n.bookVehicleTitle,
      body: _Body(
        lot: lotValue,
        vehicles: list,
        chosenId: chosen?.id,
        onChoose: (id) => setState(() => _chosenId = id),
        onAdd: _add,
        reasonText: (v, r) => reasonText(l10n, v, r),
        action: (v, r) => _action(l10n, v, r),
      ),
      bottom: list.isEmpty
          ? PrimaryButton(label: l10n.vehiclesAdd, onPressed: _add)
          : PrimaryButton(
              label: l10n.timeContinue,
              onPressed: chosen == null
                  ? null
                  : () => context.push(
                      Routes.chooseTime(widget.lotId),
                      extra: chosen,
                    ),
            ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.lot,
    required this.vehicles,
    required this.chosenId,
    required this.onChoose,
    required this.onAdd,
    required this.reasonText,
    required this.action,
  });

  final ParkingLot lot;
  final List<Vehicle> vehicles;
  final String? chosenId;
  final ValueChanged<String> onChoose;
  final VoidCallback onAdd;
  final String Function(Vehicle, VehicleIneligibility) reasonText;
  final TextAction? Function(Vehicle, VehicleIneligibility) action;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final noneEligible = vehicles.every(
      (v) => vehicleIneligibility(v, lot) != null,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Gap.md(),
        Text(lot.name, style: text.h3),
        const Gap.xs(),
        Text(
          l10n.bookVehicleIntro,
          style: text.bodySmall.copyWith(color: colors.textSecondary),
        ),
        const Gap.lg(),
        if (vehicles.isEmpty)
          AppBanner(tone: StatusTone.info, message: l10n.reviewNoVehicle)
        else ...[
          if (noneEligible) ...[
            AppBanner(
              tone: StatusTone.warning,
              message: l10n.bookVehicleNoneEligible,
            ),
            const Gap.md(),
          ],
          for (final vehicle in vehicles) ...[
            _VehicleOption(
              vehicle: vehicle,
              reason: vehicleIneligibility(vehicle, lot),
              isSelected: vehicle.id == chosenId,
              onChoose: () => onChoose(vehicle.id),
              reasonText: reasonText,
              action: action,
            ),
            const Gap.sm(),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(label: l10n.vehiclesAdd, onPressed: onAdd),
          ),
        ],
        const Gap.xl(),
      ],
    );
  }
}

class _VehicleOption extends StatelessWidget {
  const _VehicleOption({
    required this.vehicle,
    required this.reason,
    required this.isSelected,
    required this.onChoose,
    required this.reasonText,
    required this.action,
  });

  final Vehicle vehicle;
  final VehicleIneligibility? reason;
  final bool isSelected;
  final VoidCallback onChoose;
  final String Function(Vehicle, VehicleIneligibility) reasonText;
  final TextAction? Function(Vehicle, VehicleIneligibility) action;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final reason = this.reason;
    final enabled = reason == null;
    final details = [
      vehicle.nickname,
      vehicle.makeAndModel,
      vehicle.sizeLabel,
    ].nonNulls.where((d) => d.trim().isNotEmpty).join(' · ');
    final next = reason == null ? null : action(vehicle, reason);

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: isSelected,
      enabled: enabled,
      child: AppCard(
        selected: isSelected,
        onTap: enabled ? onChoose : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    !enabled
                        ? Icons.block_outlined
                        : isSelected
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
                        style: text.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: enabled ? null : colors.textSecondary,
                        ),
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
            const Gap.sm(),
            VehicleBadges(vehicle: vehicle),
            if (reason != null) ...[
              const Gap.sm(),
              Text(
                l10n.bookVehicleUnavailable(reasonText(vehicle, reason)),
                style: text.bodySmall.copyWith(color: colors.textPrimary),
              ),
              ?next,
            ],
          ],
        ),
      ),
    );
  }
}
