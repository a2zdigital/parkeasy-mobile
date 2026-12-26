import 'package:app/app/routes.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/data/guard_session.dart';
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

  Future<void> _signOut(
    BuildContext context,
    WidgetRef ref, {
    required bool onDuty,
  }) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: onDuty ? l10n.guardEndDutyConfirmTitle : l10n.signOutConfirmTitle,
      body: onDuty ? l10n.guardEndDutyConfirmBody : l10n.signOutConfirmBody,
      confirmLabel: onDuty ? l10n.guardEndDuty : l10n.profileSignOut,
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
    final guard = ref.watch(guardSessionProvider).valueOrNull;

    return AppScaffold(
      title: l10n.tabProfile,
      actions: const [GateFacilityChip()],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.lg(),
          Text(
            guard?.name ?? session.user.name ?? l10n.profileNameMissing,
            style: text.h1,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (guard != null) ...[const Gap.md(), _DutyCard(guard: guard)],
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
              if (guard == null && session.user.isOwner)
                AppListRow(
                  icon: Icons.storefront_outlined,
                  title: l10n.gateProfileUseOwnerApp,
                  subtitle: l10n.gateProfileUseOwnerAppHint,
                  onTap: () => ref
                      .read(ownerGateModeProvider.notifier)
                      .choose(gate: false),
                )
              else if (guard == null)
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
                title: guard != null ? l10n.guardEndDuty : l10n.profileSignOut,
                subtitle: guard != null ? l10n.guardEndDutyHint : null,
                isDestructive: true,
                onTap: () => _signOut(context, ref, onDuty: guard != null),
              ),
            ],
          ),
          const Gap.xl(),
        ],
      ),
    );
  }
}

/// The guard's Guard ID and duty: when it started, and when it ends on its
/// own if they forget to sign out.
class _DutyCard extends StatelessWidget {
  const _DutyCard({required this.guard});

  final GuardSession guard;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final tone = context.colors.tone(StatusTone.success);
    String time(DateTime value) =>
        TimeOfDay.fromDateTime(value.toLocal()).format(context);

    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(
          color: tone.container,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            Icon(Icons.badge_outlined, color: tone.strong),
            const Gap.md(),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.guardIdLine(guard.guardId),
                    style: text.h3.copyWith(color: tone.strong),
                  ),
                  Text(
                    l10n.guardOnDutySince(time(guard.onDutySince)),
                    style: text.body.copyWith(color: tone.strong),
                  ),
                  Text(
                    l10n.guardDutyEndsBy(time(guard.dutyEndsBy)),
                    style: text.bodySmall.copyWith(color: tone.strong),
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
