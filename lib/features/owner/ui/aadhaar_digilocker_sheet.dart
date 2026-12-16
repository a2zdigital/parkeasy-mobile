import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/config/app_identity.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/secure_area.dart';
import 'package:app/features/owner/state/aadhaar_digilocker_notifier.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How the DigiLocker sheet was closed: by a button ([done] or [later]); a
/// swipe away returns null.
enum DigilockerSheetResult { done, later }

/// Opens the DigiLocker check of the owner's Aadhaar and returns once the
/// sheet is closed.
Future<DigilockerSheetResult?> showAadhaarDigilockerSheet(
  BuildContext context,
) => showModalBottomSheet<DigilockerSheetResult>(
  context: context,
  isScrollControlled: true,
  builder: (context) => const SecureArea(child: AadhaarDigilockerSheet()),
);

/// Verifies the owner's Aadhaar with DigiLocker: consent, then DigiLocker in
/// the browser, then the result. While the sheet is open the result is asked
/// for every few seconds, when the app returns to the foreground, and when
/// the owner says they have finished.
class AadhaarDigilockerSheet extends ConsumerStatefulWidget {
  const AadhaarDigilockerSheet({super.key});

  @override
  ConsumerState<AadhaarDigilockerSheet> createState() =>
      _AadhaarDigilockerSheetState();
}

class _AadhaarDigilockerSheetState
    extends ConsumerState<AadhaarDigilockerSheet> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(aadhaarDigilockerProvider.notifier).checkNow(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _close(DigilockerSheetResult result) =>
      Navigator.of(context).pop(result);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final state = ref.watch(aadhaarDigilockerProvider);
    final notifier = ref.read(aadhaarDigilockerProvider.notifier);
    final failure = state.failure;
    final starting = state.stage == DigilockerStage.starting;

    final List<Widget> body = switch (state.stage) {
      DigilockerStage.consent || DigilockerStage.starting => [
        Text(
          l10n.identityDigilockerIntro,
          style: text.bodySmall.copyWith(color: colors.textSecondary),
        ),
        const Gap.sm(),
        CheckboxListTile(
          value: state.consent,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          onChanged: starting
              ? null
              : (value) => notifier.setConsent(value ?? false),
          title: Text(
            l10n.identityDigilockerConsent(appDisplayName),
            style: text.bodySmall,
          ),
        ),
        if (state.consentMissing)
          Text(
            l10n.identityDigilockerConsentNeeded,
            style: text.bodySmall.copyWith(color: colors.danger.solid),
          ),
        if (failure != null) ...[
          const Gap.sm(),
          AppBanner(tone: StatusTone.danger, message: l10n.describe(failure)),
          if (failure.code == ApiErrorCode.providerCheckInProgress)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.actionTryAgain,
                onPressed: starting ? null : notifier.start,
              ),
            ),
        ],
        const Gap.lg(),
        PrimaryButton(
          label: l10n.identityVerifyWithDigilocker,
          isLoading: starting,
          onPressed: starting ? null : notifier.start,
        ),
        const Gap.sm(),
        TextAction(
          label: l10n.identityDigilockerLater,
          onPressed: starting
              ? null
              : () => _close(DigilockerSheetResult.later),
        ),
      ],
      DigilockerStage.waiting => [
        AppBanner(
          tone: state.openFailed ? StatusTone.danger : StatusTone.info,
          message: state.openFailed
              ? l10n.identityDigilockerOpenFailed
              : l10n.identityDigilockerWaiting,
        ),
        const Gap.sm(),
        Text(
          state.isChecking
              ? l10n.identityDigilockerChecking
              : l10n.identityDigilockerNoAnswer,
          style: text.bodySmall.copyWith(color: colors.textSecondary),
        ),
        const Gap.lg(),
        PrimaryButton(
          label: l10n.identityDigilockerFinished,
          onPressed: notifier.checkNow,
        ),
        const Gap.sm(),
        SecondaryButton(
          label: l10n.identityDigilockerOpenAgain,
          onPressed: notifier.openDigilocker,
        ),
        const Gap.sm(),
        TextAction(
          label: l10n.identityDigilockerLater,
          onPressed: () => _close(DigilockerSheetResult.later),
        ),
      ],
      _ => [
        AppBanner(
          tone: switch (state.stage) {
            DigilockerStage.verified => StatusTone.success,
            DigilockerStage.expired ||
            DigilockerStage.denied => StatusTone.warning,
            _ => StatusTone.info,
          },
          message: switch (state.stage) {
            DigilockerStage.verified => switch (state.aadhaarLast4) {
              final last4? => l10n.identityDigilockerVerified(last4),
              null => l10n.identityDigilockerVerifiedNoDigits,
            },
            DigilockerStage.notVerified => l10n.identityDigilockerNotVerified,
            DigilockerStage.expired => l10n.identityDigilockerExpired,
            DigilockerStage.denied => l10n.identityDigilockerDenied,
            _ => l10n.identityDigilockerUnavailable,
          },
        ),
        const Gap.lg(),
        if (state.canRetry) ...[
          PrimaryButton(label: l10n.actionTryAgain, onPressed: notifier.retry),
          const Gap.sm(),
          TextAction(
            label: l10n.identityDigilockerLater,
            onPressed: () => _close(DigilockerSheetResult.later),
          ),
        ] else
          PrimaryButton(
            label: l10n.identityDigilockerDone,
            onPressed: () => _close(DigilockerSheetResult.done),
          ),
      ],
    };

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.identityDigilockerTitle, style: text.h3),
              const Gap.md(),
              ...body,
            ],
          ),
        ),
      ),
    );
  }
}
