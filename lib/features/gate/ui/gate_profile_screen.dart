import 'package:app/app/routes.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/features/gate/ui/gate_facility_chip.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Gate mode's Profile tab, kept short: who is signed in, the facilities
/// they work (and switching between them), help, the way to the customer
/// app, and sign out.
class GateProfileScreen extends ConsumerWidget {
  const GateProfileScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.signOutConfirmTitle,
      body: l10n.signOutConfirmBody,
      confirmLabel: l10n.profileSignOut,
      cancelLabel: l10n.actionCancel,
      isDestructive: true,
    );
    if (confirmed) {
      await ref.read(sessionControllerProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final session = ref.watch(sessionControllerProvider);
    if (session is! SignedIn) return const SizedBox.shrink();
    final facilities =
        ref.watch(gateFacilitiesProvider).valueOrNull ?? const <GateFacility>[];
    final current = ref.watch(currentGateFacilityProvider);

    return AppScaffold(
      title: l10n.tabProfile,
      actions: const [GateFacilityChip()],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.lg(),
          Text(
            session.user.name ?? l10n.profileNameMissing,
            style: text.h1,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          SectionHeader(l10n.gateProfileFacilities),
          AppListGroup(
            children: [
              for (final facility in facilities)
                AppListRow(
                  icon: facility.id == current?.id
                      ? Icons.check_circle
                      : Icons.local_parking_outlined,
                  title: facility.name,
                  onTap: facilities.length < 2
                      ? null
                      : () => ref
                            .read(chosenGateFacilityIdProvider.notifier)
                            .choose(facility.id),
                ),
            ],
          ),
          const Gap.lg(),
          AppListGroup(
            children: [
              AppListRow(
                icon: Icons.help_outline,
                title: l10n.profileHelp,
                onTap: () => context.push(Routes.gateProfileHelp),
              ),
              if (session.user.isOwner)
                AppListRow(
                  icon: Icons.storefront_outlined,
                  title: l10n.gateProfileUseOwnerApp,
                  subtitle: l10n.gateProfileUseOwnerAppHint,
                  onTap: () => ref
                      .read(ownerGateModeProvider.notifier)
                      .choose(gate: false),
                )
              else
                AppListRow(
                  icon: Icons.explore_outlined,
                  title: l10n.gateProfileUseCustomerApp,
                  subtitle: l10n.gateProfileUseCustomerAppHint,
                  onTap: () => ref
                      .read(prefersCustomerAppProvider.notifier)
                      .choose(customerApp: true),
                ),
            ],
          ),
          const Gap.lg(),
          AppListGroup(
            children: [
              AppListRow(
                icon: Icons.logout,
                title: l10n.profileSignOut,
                isDestructive: true,
                onTap: () => _signOut(context, ref),
              ),
            ],
          ),
          const Gap.xl(),
        ],
      ),
    );
  }
}
