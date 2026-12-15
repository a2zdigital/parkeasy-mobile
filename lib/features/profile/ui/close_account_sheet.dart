import 'package:app/core/config/app_identity.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/contact_details.dart';
import 'package:app/features/profile/state/close_account_notifier.dart';
import 'package:app/features/profile/state/support_contact_provider.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks before closing the account, saying plainly what happens. When the
/// account is closed the session ends and the app returns to Welcome,
/// where a short confirmation is shown.
Future<void> showCloseAccountSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const CloseAccountSheet(),
    );

class CloseAccountSheet extends ConsumerStatefulWidget {
  const CloseAccountSheet({super.key});

  @override
  ConsumerState<CloseAccountSheet> createState() => _CloseAccountSheetState();
}

class _CloseAccountSheetState extends ConsumerState<CloseAccountSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    // The app's root messenger outlives this sheet and the signed-in
    // pages, so the confirmation shows on Welcome.
    final messenger = ScaffoldMessenger.of(context);
    final done = context.l10n.closeAccountDone;
    final closed = await ref
        .read(closeAccountProvider.notifier)
        .close(reason: _reason.text);
    if (!closed) return;
    messenger.showSnackBar(SnackBar(content: Text(done)));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final state = ref.watch(closeAccountProvider);
    final refusal = state.refusal;
    final failure = state.failure;
    final busy = state.isSubmitting;
    // The points and a refusal say "contact support": this is how.
    final contact = ref.watch(supportContactProvider);

    final points = [
      (Icons.logout, l10n.closeAccountSignedOut),
      (Icons.person_off_outlined, l10n.closeAccountErased),
      (Icons.receipt_long_outlined, l10n.closeAccountRecordsKept),
      (Icons.phone_disabled_outlined, l10n.closeAccountPhone(appDisplayName)),
      (Icons.event_busy_outlined, l10n.closeAccountOpenBooking),
    ];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.lg,
            0,
            AppSpace.lg,
            AppSpace.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.closeAccountTitle, style: text.h3),
              for (final (icon, point) in points)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.md),
                  child: MergeSemantics(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          icon,
                          size: AppSize.iconSmall,
                          color: colors.textSecondary,
                        ),
                        const Gap.md(),
                        Expanded(child: Text(point, style: text.body)),
                      ],
                    ),
                  ),
                ),
              if (!contact.isEmpty) ...[
                const Gap.lg(),
                Text(
                  l10n.closeAccountContactTitle,
                  style: text.label.copyWith(color: colors.textSecondary),
                ),
                const Gap.sm(),
                ContactDetails(
                  email: contact.emailAddress,
                  phone: contact.phoneNumber,
                ),
              ],
              const Gap.lg(),
              AppTextField(
                key: const ValueKey('close-account-reason'),
                label: l10n.closeAccountReasonLabel,
                controller: _reason,
                enabled: !busy,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(closeAccountReasonMaxLength),
                ],
              ),
              if (refusal != null) ...[
                const Gap.sm(),
                AppBanner(
                  tone: StatusTone.warning,
                  // The API says why (an open booking; an owner account
                  // closes through support), in words meant for the person.
                  message: refusal.isEmpty ? l10n.closeAccountRefused : refusal,
                ),
              ],
              if (failure != null) ...[
                const Gap.sm(),
                AppBanner(
                  tone: StatusTone.danger,
                  message: l10n.describe(failure),
                ),
              ],
              const Gap.lg(),
              PrimaryButton(
                label: l10n.closeAccountConfirm,
                isDestructive: true,
                isLoading: busy,
                onPressed: busy ? null : _confirm,
              ),
              const Gap.sm(),
              TextAction(
                label: l10n.closeAccountKeep,
                onPressed: busy ? null : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
