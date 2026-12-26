import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/data/guard_session.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/features/gate/ui/walk_in_panel.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The top-bar chip of every gate-mode tab: the facility being worked,
/// and choosing another when the attendant has several (remembered on
/// this phone). Nothing when there is only one.
class GateFacilityChip extends ConsumerWidget {
  const GateFacilityChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facilities =
        ref.watch(gateFacilitiesProvider).valueOrNull ?? const [];
    final current = ref.watch(currentGateFacilityProvider);
    if (facilities.length < 2 || current == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpace.sm),
      child: Semantics(
        button: true,
        label: context.l10n.gateFacilityChange(current.name),
        excludeSemantics: true,
        child: ActionChip(
          avatar: const Icon(Icons.local_parking_outlined),
          label: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSize.gateFacilityChipMaxWidth,
            ),
            child: Text(current.name, overflow: TextOverflow.ellipsis),
          ),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          onPressed: () => chooseGateFacility(context, ref, facilities),
        ),
      ),
    );
  }
}

/// Lists the attendant's facilities and switches to the one chosen.
Future<void> chooseGateFacility(
  BuildContext context,
  WidgetRef ref,
  List<GateFacility> facilities,
) async {
  final current = ref.read(currentGateFacilityProvider);
  final chosen = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSize.screenPadding,
          0,
          AppSize.screenPadding,
          AppSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              sheetContext.l10n.gateFacilityChooseTitle,
              style: sheetContext.text.h2,
            ),
            const Gap.md(),
            Flexible(
              child: SingleChildScrollView(
                child: AppListGroup(
                  children: [
                    for (final facility in facilities)
                      AppListRow(
                        icon: facility.id == current?.id
                            ? Icons.check_circle
                            : Icons.local_parking_outlined,
                        title: facility.name,
                        onTap: () =>
                            Navigator.of(sheetContext).pop(facility.id),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (chosen != null) {
    await ref.read(chosenGateFacilityIdProvider.notifier).choose(chosen);
  }
}

/// The floating "+ Walk-in" of the Gate and Inside tabs: parks a car that
/// came without a booking at the current facility.
class GateWalkInButton extends ConsumerWidget {
  const GateWalkInButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final facility = ref.watch(currentGateFacilityProvider);
    if (facility == null || !ref.watch(gateAccessProvider).parkWalkIns) {
      return const SizedBox.shrink();
    }

    return FloatingActionButton.extended(
      heroTag: null,
      onPressed: () => parkWalkIn(context, facility.id),
      icon: const Icon(Icons.add),
      label: Text(context.l10n.gateWalkInAction),
    );
  }
}
