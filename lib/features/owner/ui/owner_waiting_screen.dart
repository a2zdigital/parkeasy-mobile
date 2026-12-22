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
import 'package:app/features/booking/ui/live_booking_refresh.dart';
import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/data/models/verification_status.dart';
import 'package:app/features/owner/state/owner_application_notifier.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// "We're confirming your details": shown after the owner's details were
/// accepted and while approval runs in the background. The application is
/// read again every few seconds; once approved the app learns the owner
/// role and the router opens Add facility by itself, so the owner never
/// meets a facility screen that would refuse them.
class OwnerWaitingScreen extends ConsumerWidget {
  const OwnerWaitingScreen({this.results = const [], super.key});

  /// What the checks found when the details were sent; empty on a return.
  final List<OnboardingFieldResult> results;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final application = ref.watch(ownerApplicationProvider);

    return application.when(
      loading: () => AppScaffold(
        title: l10n.owWaitScreenTitle,
        body: const Column(children: [Gap.lg(), SkeletonCard()]),
      ),
      error: (error, _) => AppScaffold(
        title: l10n.owWaitScreenTitle,
        body: Center(
          child: ErrorState(
            failure: error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(ownerApplicationProvider),
          ),
        ),
      ),
      data: (state) {
        final owner = state.application;
        final status = owner?.verificationStatus;
        final colors = context.colors;
        final text = context.text;
        final notifier = ref.read(ownerApplicationProvider.notifier);

        final (
          IconData icon,
          Color color,
          String title,
          String body,
        ) = switch (status) {
          VerificationStatus.approved => (
            Icons.verified_outlined,
            colors.success.solid,
            l10n.ownerApprovedTitle,
            l10n.ownerApprovedBody(owner!.businessName),
          ),
          VerificationStatus.rejected => (
            Icons.block_outlined,
            colors.danger.solid,
            l10n.ownerRejectedTitle,
            l10n.owRejectedBody,
          ),
          null => (
            Icons.edit_note_outlined,
            colors.textSecondary,
            l10n.owNoDetailsTitle,
            l10n.owNoDetailsBody,
          ),
          _ => (
            Icons.hourglass_top_outlined,
            colors.warning.solid,
            l10n.owWaitTitle,
            l10n.owWaitBody,
          ),
        };
        final waiting =
            owner != null &&
            status != VerificationStatus.approved &&
            status != VerificationStatus.rejected;
        final reason = owner?.rejectionReason;

        final Widget bottom = switch (status) {
          VerificationStatus.approved => PrimaryButton(
            label: l10n.ownerAddFirstFacility,
            onPressed: notifier.confirmApproval,
          ),
          VerificationStatus.rejected || null => PrimaryButton(
            label: l10n.owFixDetails,
            onPressed: () => context.go(Routes.owner),
          ),
          _ => PrimaryButton(label: l10n.ownerWaitingApproval, onPressed: null),
        };

        return AppScaffold(
          title: l10n.owWaitScreenTitle,
          scrollable: false,
          bottom: bottom,
          body: RefreshIndicator(
            onRefresh: notifier.refresh,
            child: ListView(
              children: [
                LiveBookingRefresh(
                  active: waiting,
                  every: const Duration(seconds: 5),
                  onTick: notifier.refresh,
                ),
                const Gap.xxl(),
                ExcludeSemantics(
                  child: Icon(icon, size: AppSize.touchTarget, color: color),
                ),
                const Gap.lg(),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: Text(
                    title,
                    style: text.h2,
                    textAlign: TextAlign.center,
                  ),
                ),
                const Gap.sm(),
                Text(
                  body,
                  style: text.body.copyWith(color: colors.textSecondary),
                  textAlign: TextAlign.center,
                ),
                if (status == VerificationStatus.rejected &&
                    reason != null &&
                    reason.isNotEmpty) ...[
                  const Gap.lg(),
                  AppBanner(
                    tone: StatusTone.danger,
                    message: l10n.ownerRejectedReason(reason),
                  ),
                ],
                if (results.any(_worthShowing)) ...[
                  SectionHeader(l10n.owResultsTitle),
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, result)
                            in results.where(_worthShowing).indexed) ...[
                          if (index > 0) const Gap.md(),
                          _ResultRow(result: result),
                        ],
                      ],
                    ),
                  ),
                ],
                if (waiting) ...[
                  const Gap.lg(),
                  Center(
                    child: TextAction(
                      label: l10n.owChangeDetails,
                      onPressed: () => context.go(Routes.owner),
                    ),
                  ),
                ],
                const Gap.xl(),
              ],
            ),
          ),
        );
      },
    );
  }

  static bool _worthShowing(OnboardingFieldResult result) =>
      result.field != null &&
      result.status != FieldCheckStatus.notProvided &&
      result.status != FieldCheckStatus.unknown;
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.result});

  final OnboardingFieldResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final text = context.text;
    final name = switch (result.field!) {
      OnboardingField.pan => l10n.identityPanNumber,
      OnboardingField.bankAccount => l10n.odBankSection,
      OnboardingField.upiId => l10n.upiIdLabel,
      OnboardingField.gstin => l10n.odGstLabel,
    };
    final (IconData icon, Color color, String status) = switch (result.status) {
      FieldCheckStatus.verified => (
        Icons.check_circle,
        colors.success.solid,
        l10n.odVerified,
      ),
      FieldCheckStatus.failed => (
        Icons.error_outline,
        colors.danger.solid,
        l10n.owFixLater,
      ),
      _ => (Icons.schedule, colors.warning.solid, l10n.odChecking),
    };

    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppSize.iconSmall, color: color),
          const Gap.md(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$name · $status', style: text.body),
                if (result.message.isNotEmpty) ...[
                  const Gap.xs(),
                  Text(
                    result.message,
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
