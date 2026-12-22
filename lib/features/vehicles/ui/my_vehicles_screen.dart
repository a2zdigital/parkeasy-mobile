import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:app/features/vehicles/state/vehicles_notifier.dart';
import 'package:app/features/vehicles/ui/vehicle_trust.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

enum _VehicleAction { makeDefault, rename, reportMisuse, remove }

/// The customer's vehicles: add, rename, choose the default, remove.
class MyVehiclesScreen extends ConsumerWidget {
  const MyVehiclesScreen({super.key});

  Future<void> _act(
    BuildContext context,
    WidgetRef ref,
    Vehicle vehicle,
    _VehicleAction action,
  ) async {
    final l10n = context.l10n;
    final notifier = ref.read(vehiclesProvider.notifier);
    final ApiException? failure;
    switch (action) {
      case _VehicleAction.makeDefault:
        failure = await notifier.makeDefault(vehicle.id);
      case _VehicleAction.rename:
        final name = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          builder: (context) => _RenameSheet(initial: vehicle.nickname ?? ''),
        );
        if (name == null) return;
        failure = await notifier.rename(vehicle.id, name);
      case _VehicleAction.reportMisuse:
        await showMisuseReportSheet(context, vehicle: vehicle);
        return;
      case _VehicleAction.remove:
        final confirmed = await showConfirmDialog(
          context,
          title: l10n.vehicleRemoveTitle(vehicle.registrationNumber),
          body: l10n.vehicleRemoveBody,
          confirmLabel: l10n.vehicleRemove,
          cancelLabel: l10n.actionCancel,
          isDestructive: true,
        );
        if (!confirmed) return;
        failure = await notifier.remove(vehicle.id);
    }
    if (failure != null && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.describe(failure))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final vehicles = ref.watch(vehiclesProvider);

    return AppScaffold(
      title: l10n.vehiclesTitle,
      scrollable: false,
      bottom: PrimaryButton(
        label: l10n.vehiclesAdd,
        onPressed: () => context.push(Routes.vehiclesAdd),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(vehiclesProvider),
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.md),
          children: vehicles.when(
            loading: () => const [SkeletonCard(), Gap.md(), SkeletonCard()],
            error: (error, _) => [
              ErrorState(
                failure: error is ApiException
                    ? error
                    : const ApiException(code: ApiErrorCode.unknown),
                onRetry: () => ref.invalidate(vehiclesProvider),
              ),
            ],
            data: (list) => list.isEmpty
                ? [
                    EmptyState(
                      icon: Icons.directions_car_outlined,
                      title: l10n.vehiclesEmptyTitle,
                      body: l10n.vehiclesEmptyBody,
                    ),
                  ]
                : [
                    for (final (index, vehicle) in list.indexed) ...[
                      if (index > 0) const Gap.sm(),
                      VehicleCard(
                        vehicle: vehicle,
                        onConfirm: () => showVehicleConfirmSheet(
                          context,
                          vehicleId: vehicle.id,
                          registrationNumber: vehicle.registrationNumber,
                        ),
                        trailing: PopupMenuButton<_VehicleAction>(
                          tooltip: l10n.vehicleActions(
                            vehicle.registrationNumber,
                          ),
                          onSelected: (action) =>
                              _act(context, ref, vehicle, action),
                          itemBuilder: (context) => [
                            if (!vehicle.isDefault)
                              PopupMenuItem(
                                value: _VehicleAction.makeDefault,
                                child: Text(l10n.vehicleMakeDefault),
                              ),
                            PopupMenuItem(
                              value: _VehicleAction.rename,
                              child: Text(l10n.vehicleRename),
                            ),
                            if (vehicle.canReportMisuse)
                              PopupMenuItem(
                                value: _VehicleAction.reportMisuse,
                                child: Text(l10n.vehicleReportMisuse),
                              ),
                            PopupMenuItem(
                              value: _VehicleAction.remove,
                              child: Text(l10n.vehicleRemove),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
          ),
        ),
      ),
    );
  }
}

class _RenameSheet extends StatefulWidget {
  const _RenameSheet({required this.initial});

  final String initial;

  @override
  State<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<_RenameSheet> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSize.screenPadding,
          0,
          AppSize.screenPadding,
          AppSpace.xl + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.vehicleRenameTitle, style: context.text.h2),
            const Gap.md(),
            AppTextField(
              label: l10n.vehicleNicknameLabel,
              hintText: l10n.vehicleNicknameHint,
              controller: _name,
              autofocus: true,
              textInputAction: TextInputAction.done,
              inputFormatters: [LengthLimitingTextInputFormatter(50)],
              onSubmitted: (_) => Navigator.of(context).pop(_name.text),
            ),
            const Gap.md(),
            PrimaryButton(
              label: l10n.vehicleSave,
              onPressed: () => Navigator.of(context).pop(_name.text),
            ),
          ],
        ),
      ),
    );
  }
}

/// The app's name for a vehicle size.
String vehicleSizeName(AppLocalizations l10n, VehicleSize size) =>
    switch (size) {
      VehicleSize.twoWheeler => l10n.vehicleSizeTwoWheeler,
      VehicleSize.threeWheeler => l10n.vehicleSizeThreeWheeler,
      VehicleSize.compact => l10n.vehicleSizeCompact,
      VehicleSize.sedan => l10n.vehicleSizeSedan,
      VehicleSize.suv => l10n.vehicleSizeSuv,
      VehicleSize.large => l10n.vehicleSizeLarge,
      VehicleSize.unknown => size.wire,
    };

/// One vehicle: its number, then what the RC says about it.
class VehicleCard extends StatelessWidget {
  const VehicleCard({
    required this.vehicle,
    this.trailing,
    this.onConfirm,
    super.key,
  });

  final Vehicle vehicle;

  /// Opens "Is this your vehicle?"; offered while the API asks for it.
  final VoidCallback? onConfirm;

  /// Actions for the vehicle, beside its number.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final size = vehicle.sizeClass;
    final details = <(String, String)>[
      if (vehicle.makeAndModel case final name?) (l10n.vehicleMakeModel, name),
      if (vehicle.colour case final colour?) (l10n.vehicleColour, colour),
      if (vehicle.seatCapacity case final seats?) (l10n.vehicleSeats, '$seats'),
      if (size != null)
        (
          l10n.vehicleSize,
          size == VehicleSize.unknown
              ? vehicle.sizeLabel ?? size.wire
              : vehicleSizeName(l10n, size),
        ),
      if (vehicle.fuel case final fuel?) (l10n.vehicleFuel, fuel),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(vehicle.registrationNumber, style: text.h3),
                    if (vehicle.nickname case final nickname?)
                      Text(
                        nickname,
                        style: text.bodySmall.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              if (vehicle.isDefault)
                StatusChip(tone: StatusTone.info, label: l10n.vehicleDefault),
              ?trailing,
            ],
          ),
          if (VehicleBadges.badgesFor(l10n, vehicle).isNotEmpty) ...[
            const Gap.sm(),
            VehicleBadges(vehicle: vehicle),
          ],
          if (vehicle.relationshipRequired && onConfirm != null) ...[
            const Gap.md(),
            AppBanner(
              tone: StatusTone.info,
              message: l10n.vehicleConfirmNeeded,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.vehicleConfirmAction,
                onPressed: onConfirm,
              ),
            ),
          ],
          if (details.isNotEmpty) const Gap.md(),
          for (final (label, value) in details)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const Gap.lg(),
                    Expanded(
                      child: Text(
                        value,
                        style: text.bodySmall,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (vehicle.sizeSource == 'customer') ...[
            const Gap.xs(),
            Text(
              l10n.vehicleSizeChosen,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
