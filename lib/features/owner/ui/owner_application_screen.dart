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
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/auth/state/phone_number.dart';
import 'package:app/features/auth/state/registration_role.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/booking/ui/live_booking_refresh.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/data/models/parking_owner.dart';
import 'package:app/features/owner/data/models/verification_status.dart';
import 'package:app/features/owner/state/owner_application_notifier.dart';
import 'package:app/features/owner/state/owner_documents_notifier.dart';
import 'package:app/features/owner/ui/identity_cards_section.dart';
import 'package:app/features/owner/ui/owner_documents_section.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The way into the owner area: apply, see where the application stands,
/// and enter once it is approved.
class OwnerApplicationScreen extends ConsumerStatefulWidget {
  const OwnerApplicationScreen({super.key});

  @override
  ConsumerState<OwnerApplicationScreen> createState() =>
      _OwnerApplicationScreenState();
}

class _OwnerApplicationScreenState
    extends ConsumerState<OwnerApplicationScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit({String? verifiedPhone}) => ref
      .read(ownerApplicationProvider.notifier)
      .apply(
        businessName: _name.text,
        contactPhone: verifiedPhone ?? _phone.text,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final application = ref.watch(ownerApplicationProvider);
    final verifiedPhone = switch (ref.watch(sessionControllerProvider)) {
      SignedIn(user: final user, registrationRole: RegistrationRole.owner) =>
        user.phone,
      _ => null,
    };

    return application.when(
      loading: () => AppScaffold(
        title: l10n.profileOwnerArea,
        body: const Column(children: [Gap.lg(), SkeletonCard()]),
      ),
      error: (error, _) => AppScaffold(
        title: l10n.profileOwnerArea,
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
        final existing = state.application;
        if (existing != null) return _Status(application: existing);

        final failure = state.failure;
        void clear(String _) =>
            ref.read(ownerApplicationProvider.notifier).clearProblems();

        return AppScaffold(
          title: l10n.ownerApplyTitle,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Gap.md(),
              Text(
                l10n.ownerApplyBody,
                style: context.text.body.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
              const Gap.xl(),
              AppTextField(
                label: l10n.ownerBusinessName,
                controller: _name,
                enabled: !state.isSubmitting,
                errorText: state.isNameMissing
                    ? l10n.ownerBusinessNameRequired
                    : null,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                onChanged: clear,
              ),
              if (verifiedPhone != null) ...[
                const Gap.sm(),
                Text(
                  l10n.ownerVerifiedContact(PhoneNumber.format(verifiedPhone)),
                  style: context.text.body.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ] else ...[
                const Gap.sm(),
                AppTextField(
                  label: l10n.ownerContactPhone,
                  controller: _phone,
                  enabled: !state.isSubmitting,
                  prefixText: '${PhoneNumber.countryCode} ',
                  helperText: l10n.phoneHelper,
                  errorText: state.isPhoneInvalid ? l10n.phoneInvalid : null,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(
                      PhoneNumber.nationalLength,
                    ),
                  ],
                  onChanged: clear,
                  onSubmitted: (_) => _submit(),
                ),
              ],
              if (failure != null) ...[
                const Gap.sm(),
                AppBanner(
                  tone: StatusTone.danger,
                  message: l10n.describe(failure),
                ),
              ],
            ],
          ),
          bottom: PrimaryButton(
            label: l10n.ownerApplySubmit,
            isLoading: state.isSubmitting,
            onPressed: () => _submit(verifiedPhone: verifiedPhone),
          ),
        );
      },
    );
  }
}

class _Status extends ConsumerWidget {
  const _Status({required this.application});

  final ParkingOwner application;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.colors;
    final reason = application.rejectionReason;

    final (
      IconData icon,
      Color color,
      String title,
      String body,
    ) = switch (application.verificationStatus) {
      VerificationStatus.approved => (
        Icons.verified_outlined,
        colors.success.solid,
        l10n.ownerApprovedTitle,
        l10n.ownerApprovedBody(application.businessName),
      ),
      VerificationStatus.rejected => (
        Icons.block_outlined,
        colors.danger.solid,
        l10n.ownerRejectedTitle,
        l10n.ownerRejectedBody,
      ),
      VerificationStatus.pending || VerificationStatus.unknown => (
        Icons.hourglass_empty_outlined,
        colors.warning.solid,
        l10n.ownerPendingTitle,
        l10n.ownerPendingBody(application.businessName),
      ),
    };
    final isApproved =
        application.verificationStatus == VerificationStatus.approved;
    final hasOwnerRole = switch (ref.watch(sessionControllerProvider)) {
      SignedIn(user: final user) => user.isOwner,
      _ => false,
    };
    final documents =
        ref.watch(ownerDocumentsProvider).valueOrNull?.documents ??
        const <OwnerDocument>[];
    // Only the PAN is required; an Aadhaar card is optional.
    final cardsDone = IdentityCardsSection.requiredAdded(documents);
    final cardsVerified = IdentityCardsSection.requiredVerified(documents);
    final isRejected =
        application.verificationStatus == VerificationStatus.rejected;
    final applicationState = ref.watch(ownerApplicationProvider).valueOrNull;
    final isSubmitting = applicationState?.isSubmitting ?? false;
    final failure = applicationState?.failure;

    return AppScaffold(
      title: l10n.profileOwnerArea,
      scrollable: false,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(ownerApplicationProvider),
        child: ListView(
          children: [
            const Gap.xxl(),
            ExcludeSemantics(
              child: Icon(icon, size: AppSize.touchTarget, color: color),
            ),
            const Gap.lg(),
            Text(title, style: context.text.h2, textAlign: TextAlign.center),
            const Gap.sm(),
            Text(
              body,
              style: context.text.body.copyWith(color: colors.textSecondary),
              textAlign: TextAlign.center,
            ),
            // Rejected: what to fix, said plainly, before anything else.
            if (isRejected && reason != null && reason.isNotEmpty) ...[
              const Gap.lg(),
              AppBanner(
                tone: StatusTone.danger,
                message: l10n.ownerRejectedReason(reason),
              ),
            ],
            if (failure != null) ...[
              const Gap.sm(),
              AppBanner(
                tone: StatusTone.danger,
                message: l10n.describe(failure),
              ),
            ],
            const Gap.xl(),
            OwnerDocumentsSection(
              canRemove: !isApproved,
              onCardsComplete: () {
                final verified = IdentityCardsSection.requiredVerified(
                  ref.read(ownerDocumentsProvider).valueOrNull?.documents ??
                      const <OwnerDocument>[],
                );
                // The PAN passed: approval may follow within moments, so
                // the owner stays here and the owner area opens by itself.
                if (verified && !isApproved) {
                  ref.read(ownerApplicationProvider.notifier).refresh();
                  return;
                }
                goHomeAfterIdentityCards(
                  context,
                  ref,
                  ownerArea: isApproved && hasOwnerRole,
                );
              },
            ),
            LiveBookingRefresh(
              active: !isApproved && !isRejected && cardsVerified,
              every: const Duration(seconds: 10),
              onTick: ref.read(ownerApplicationProvider.notifier).refresh,
            ),
            const Gap.md(),
            // Approval also needs the account the owner is paid to.
            AppListGroup(
              children: [
                AppListRow(
                  icon: Icons.account_balance_outlined,
                  title: l10n.profileBankAccount,
                  subtitle: l10n.profileBankAccountHint,
                  onTap: () => context.push(Routes.ownerBankAccount),
                ),
              ],
            ),
            // Waiting: what is checked, what is done and what comes next,
            // under the cards the owner is asked to add first.
            if (!isApproved && !isRejected) ...[
              const Gap.xl(),
              _NextSteps(cardsDone: cardsDone, cardsVerified: cardsVerified),
            ],
            const Gap.xl(),
          ],
        ),
      ),
      bottom: isApproved && hasOwnerRole
          ? PrimaryButton(
              label: l10n.ownerOpen,
              onPressed: () => context.go(Routes.ownerBookings),
            )
          : isRejected
          ? PrimaryButton(
              label: l10n.ownerApplyAgain,
              isLoading: isSubmitting,
              onPressed: isSubmitting
                  ? null
                  : () => ref.read(ownerApplicationProvider.notifier).reapply(),
            )
          : cardsDone
          // The PAN is in: nothing more is required here while staff review.
          ? PrimaryButton(
              label: l10n.identityGoHome,
              onPressed: () => leaveApplicationForHome(context, ref),
            )
          : null,
    );
  }
}

/// What happens with an application waiting for review: each step done,
/// the current one, and the ones after it.
class _NextSteps extends StatelessWidget {
  const _NextSteps({required this.cardsDone, required this.cardsVerified});

  final bool cardsDone;
  final bool cardsVerified;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final steps = <(String, String, _StepState)>[
      (l10n.ownerStepSent, l10n.ownerStepSentHint, _StepState.done),
      (
        l10n.ownerStepCards,
        l10n.ownerStepCardsHint,
        cardsDone ? _StepState.done : _StepState.current,
      ),
      (
        l10n.ownerStepVerified,
        l10n.ownerStepVerifiedHint,
        cardsVerified
            ? _StepState.done
            : (cardsDone ? _StepState.current : _StepState.later),
      ),
      (
        l10n.ownerStepReview,
        l10n.ownerStepReviewHint,
        cardsDone ? _StepState.current : _StepState.later,
      ),
      (l10n.ownerStepFacility, l10n.ownerStepFacilityHint, _StepState.later),
    ];

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.ownerNextStepsTitle, style: context.text.h3),
          const Gap.md(),
          for (final (index, (title, hint, state)) in steps.indexed) ...[
            if (index > 0) const Gap.md(),
            _StepRow(title: title, hint: hint, state: state),
          ],
        ],
      ),
    );
  }
}

enum _StepState { done, current, later }

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.title,
    required this.hint,
    required this.state,
  });

  final String title;
  final String hint;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    final (IconData icon, Color color, String status) = switch (state) {
      _StepState.done => (
        Icons.check_circle,
        colors.success.solid,
        l10n.ownerStepDone,
      ),
      _StepState.current => (
        Icons.radio_button_checked,
        colors.primary,
        l10n.ownerStepNow,
      ),
      _StepState.later => (
        Icons.radio_button_unchecked,
        colors.textSecondary,
        l10n.ownerStepLater,
      ),
    };

    return Semantics(
      label: '$title, $status',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AppSize.iconSmall, color: color),
          const Gap.md(),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.body.copyWith(
                    fontWeight: state == _StepState.current
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: state == _StepState.later
                        ? colors.textSecondary
                        : colors.textPrimary,
                  ),
                ),
                Text(
                  hint,
                  style: context.text.bodySmall.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
