import 'package:app/app/routes.dart';
import 'package:app/core/motion/motion.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/features/auth/state/phone_number.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/features/profile/ui/close_account_sheet.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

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
    final session = ref.watch(sessionControllerProvider);
    if (session is! SignedIn) {
      // The router is about to leave this screen.
      return const SizedBox.shrink();
    }
    final user = session.user;
    final hasGate =
        ref.watch(gateFacilitiesProvider).valueOrNull?.isNotEmpty ?? false;

    Future<void> editProfile() async {
      final saved = await context.push<bool>(
        user.isOwner ? Routes.ownerProfileEdit : Routes.profileEdit,
      );
      if (saved == true && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.profileSaved)));
      }
    }

    return AppScaffold(
      title: l10n.profileTitle,
      centerTitle: true,
      headerOverlap: AppSize.profileOverlap,
      // Everything the person has given the app, in one place.
      actions: [
        IconButton(
          tooltip: l10n.myDetailsTitle,
          icon: const Icon(Icons.badge_outlined),
          onPressed: () => context.push(
            user.isOwner ? Routes.ownerProfileDetails : Routes.profileDetails,
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FadeSlideIn(
            child: _Header(
              name: user.name,
              rows: [
                (
                  Icons.phone_outlined,
                  l10n.profilePhone,
                  PhoneNumber.format(user.phone),
                ),
                (
                  Icons.mail_outline,
                  l10n.profileEmail,
                  user.email ?? l10n.profileEmailMissing,
                ),
              ],
            ),
          ),
          const Gap.lg(),
          FadeSlideIn(
            index: 1,
            child: AppListGroup(
              children: [
                AppListRow(
                  icon: Icons.edit_outlined,
                  title: l10n.profileEdit,
                  onTap: editProfile,
                ),
                if (!user.isOwner)
                  AppListRow(
                    icon: Icons.directions_car_outlined,
                    title: l10n.profileVehicles,
                    subtitle: l10n.profileVehiclesHint,
                    onTap: () => context.push(Routes.vehicles),
                  ),
                // Only for a gate attendant who chose the customer app:
                // the way back to gate mode.
                if (!user.isOwner && hasGate)
                  AppListRow(
                    icon: Icons.qr_code_scanner,
                    title: l10n.profileBackToGate,
                    subtitle: l10n.profileBackToGateHint,
                    onTap: () => ref
                        .read(prefersCustomerAppProvider.notifier)
                        .choose(customerApp: false),
                  ),
                // An owner with an approved facility can work its gate.
                if (user.isOwner && hasGate)
                  AppListRow(
                    icon: Icons.qr_code_scanner,
                    title: l10n.profileGateMode,
                    subtitle: l10n.profileGateModeHint,
                    onTap: () => ref
                        .read(ownerGateModeProvider.notifier)
                        .choose(gate: true),
                  ),
                if (user.isOwner)
                  AppListRow(
                    icon: Icons.description_outlined,
                    title: l10n.profileDocuments,
                    onTap: () => context.push(Routes.ownerProfileDocuments),
                  ),
                if (user.isOwner)
                  AppListRow(
                    icon: Icons.account_balance_outlined,
                    title: l10n.profileBankAccount,
                    subtitle: l10n.profileBankAccountHint,
                    onTap: () => context.push(Routes.ownerBankAccount),
                  ),
                if (user.isOwner)
                  AppListRow(
                    icon: Icons.qr_code_2_outlined,
                    title: l10n.upiIdTitle,
                    subtitle: l10n.profileUpiIdHint,
                    onTap: () => context.push(Routes.ownerUpiId),
                  ),
                if (user.isOwner)
                  AppListRow(
                    icon: Icons.receipt_long_outlined,
                    title: l10n.gstTitle,
                    subtitle: l10n.profileGstHint,
                    onTap: () => context.push(Routes.ownerProfileGst),
                  ),
                AppListRow(
                  icon: Icons.help_outline,
                  title: l10n.profileHelp,
                  onTap: () => context.push(
                    user.isOwner ? Routes.ownerProfileHelp : Routes.profileHelp,
                  ),
                ),
              ],
            ),
          ),
          const Gap.lg(),
          FadeSlideIn(
            index: 2,
            child: AppListGroup(
              children: [
                AppListRow(
                  icon: Icons.logout,
                  title: l10n.profileSignOut,
                  isDestructive: true,
                  onTap: () => _signOut(context, ref),
                ),
                AppListRow(
                  icon: Icons.person_remove_outlined,
                  title: l10n.profileCloseAccount,
                  isDestructive: true,
                  onTap: () => showCloseAccountSheet(context),
                ),
              ],
            ),
          ),
          const Gap.md(),
          // Small, below everything: always reachable, never in the way.
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpace.sm,
            children: [
              TextAction(
                label: l10n.legalPrivacyPolicy,
                onPressed: () => context.push(Routes.privacyPolicy),
              ),
              TextAction(
                label: l10n.legalTermsConditions,
                onPressed: () => context.push(Routes.termsConditions),
              ),
            ],
          ),
          const Gap.xl(),
        ],
      ),
    );
  }
}

/// The person at the top of Profile: their photo circle (their initials,
/// as there are no photos) over the edge of a card with their name and how
/// to reach them.
class _Header extends StatelessWidget {
  const _Header({required this.name, required this.rows});

  final String? name;
  final List<(IconData icon, String label, String value)> rows;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;
    const half = AppSize.profilePhoto / 2;

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Container(
          margin: const EdgeInsets.only(top: half),
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            half + AppSpace.md,
            AppSpace.lg,
            AppSpace.lg,
          ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: AppRadius.cardAll,
            border: Border.all(color: colors.border),
            boxShadow: AppShadows.card(colors),
          ),
          child: Column(
            children: [
              Text(
                name ?? context.l10n.profileNameMissing,
                style: text.h1,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Gap.xs(),
              for (final (icon, label, value) in rows)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.md),
                  child: MergeSemantics(
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: AppSize.iconSmall,
                          color: colors.textSecondary,
                        ),
                        const Gap.md(),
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
                            style: text.body,
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(AppSpace.xs),
          decoration: BoxDecoration(
            color: colors.surface,
            shape: BoxShape.circle,
            boxShadow: AppShadows.raised(colors),
          ),
          child: AppAvatar(
            name: name,
            size: AppSize.profilePhoto - AppSpace.xs * 2,
          ),
        ),
      ],
    );
  }
}
