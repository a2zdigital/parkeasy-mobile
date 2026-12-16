import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/owner/data/models/approval_status.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/data/models/parking_lot_input.dart';
import 'package:app/features/owner/data/models/setup_progress.dart';
import 'package:app/features/owner/state/owner_facility_notifier.dart';
import 'package:app/features/owner/ui/facility_form_screen.dart';
import 'package:app/features/owner/ui/facility_screen.dart';
import 'package:app/features/owner/ui/facility_standing.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/features/parking_lot/data/models/rate_type.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The words for a set-up step.
String setupStepTitle(AppLocalizations l10n, SetupStep step) => switch (step) {
  SetupStep.details => l10n.setupStepDetails,
  SetupStep.location => l10n.setupStepLocation,
  SetupStep.photos => l10n.setupStepPhotos,
  SetupStep.amenities => l10n.setupStepAmenities,
  SetupStep.gates => l10n.setupStepGates,
  SetupStep.rates => l10n.setupStepRates,
  SetupStep.hours => l10n.setupStepHours,
};

/// Loads one facility for a screen of the set-up, with its loading and
/// error states, and builds [data] once it is there.
class _FacilityLoader extends ConsumerWidget {
  const _FacilityLoader({
    required this.id,
    required this.title,
    required this.data,
  });

  final String id;
  final String title;
  final Widget Function(OwnerFacilityState state) data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = ownerFacilityProvider(id);
    return ref
        .watch(provider)
        .when(
          loading: () => AppScaffold(
            title: title,
            body: const Column(
              children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
            ),
          ),
          error: (error, _) {
            final failure = error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown);
            return AppScaffold(
              title: title,
              body: Center(
                child: ErrorState(
                  failure: failure,
                  message: ownerAccessText(context.l10n, failure),
                  onRetry: () => ref.invalidate(provider),
                ),
              ),
            );
          },
          data: data,
        );
  }
}

/// The guided set-up of a facility: every step with whether the API counts
/// it done, the required ones marked, any step one tap away, and a review
/// with Submit once the API says the facility can be submitted. Each step
/// saves on its own, so the owner can leave and come back.
///
/// A step that saves goes straight on to the next step still to do; after
/// the last required one the owner lands back here, on Review and submit.
/// Back from any step returns here.
class FacilitySetupScreen extends StatelessWidget {
  const FacilitySetupScreen({
    required this.id,
    this.continueNext = false,
    super.key,
  });

  final String id;

  /// Open the first step still to do as soon as the hub is shown, as after
  /// creating the facility.
  final bool continueNext;

  @override
  Widget build(BuildContext context) => _FacilityLoader(
    id: id,
    title: context.l10n.setupTitle,
    data: (state) =>
        _SetupHub(id: id, state: state, continueNext: continueNext),
  );
}

class _SetupHub extends ConsumerStatefulWidget {
  const _SetupHub({
    required this.id,
    required this.state,
    required this.continueNext,
  });

  final String id;
  final OwnerFacilityState state;
  final bool continueNext;

  @override
  ConsumerState<_SetupHub> createState() => _SetupHubState();
}

class _SetupHubState extends ConsumerState<_SetupHub> {
  bool _pinning = false;
  ApiException? _pinFailure;

  @override
  void initState() {
    super.initState();
    if (widget.continueNext) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final state = widget.state;
        final progress = state.facility.setupProgress;
        final next = progress.next;
        if (state.canEdit && !progress.canSubmit && next != null) {
          _open(next);
        }
      });
    }
  }

  /// Opens [step]. When the step reports it saved (its screen closes with
  /// true), the next step still to do opens at once.
  Future<void> _open(SetupStep step) async {
    final id = widget.id;
    final String route;
    switch (step) {
      case SetupStep.location:
        // No screen of its own: the map, then on.
        return _pinAndAdvance();
      case SetupStep.details:
        route = Routes.ownerFacilityEdit(id);
      case SetupStep.photos:
        route = Routes.ownerFacilityPhotos(id);
      case SetupStep.amenities:
        route = Routes.ownerFacilityAmenities(id);
      case SetupStep.gates:
        route = Routes.ownerFacilityGates(id);
      case SetupStep.rates:
        route = Routes.ownerFacilityRates(id);
      case SetupStep.hours:
        route = Routes.ownerFacilityHours(id);
    }
    final saved = await context.push<bool>(route);
    if (saved == true && mounted) await _advance(step);
  }

  Future<void> _pinAndAdvance() async {
    final pinned = await _pin();
    if (pinned && mounted) await _advance(SetupStep.location);
  }

  /// Goes on from [done] to the next step still to do, as the API now
  /// counts them. Stays here, on Review and submit, when the facility can
  /// be submitted or nothing else is left.
  Future<void> _advance(SetupStep done) async {
    final provider = ownerFacilityProvider(widget.id);
    final OwnerFacilityState fresh;
    try {
      fresh = await ref.read(provider.future);
    } on Object {
      return;
    }
    if (!mounted || !fresh.canEdit) return;
    final progress = fresh.facility.setupProgress;
    final next = progress.next;
    if (progress.canSubmit || next == null || next == done) return;
    await _open(next);
  }

  /// The Location step: the map opens on the facility's pin, and the
  /// confirmed point is saved at once. True when it was saved.
  Future<bool> _pin() async {
    final lot = widget.state.facility.lot;
    final picked = await pickLocationOnMap(
      context,
      start: (latitude: lot.latitude, longitude: lot.longitude),
      startIsKnown: true,
    );
    if (picked == null || !mounted) return false;
    setState(() {
      _pinning = true;
      _pinFailure = null;
    });
    try {
      await ref
          .read(ownerFacilityProvider(widget.id).notifier)
          .saveDetails(
            ParkingLotInput(
              // Six decimals is about 10 cm: enough for an entrance.
              latitude: double.parse(picked.latitude.toStringAsFixed(6)),
              longitude: double.parse(picked.longitude.toStringAsFixed(6)),
            ),
          );
      return true;
    } on ApiException catch (failure) {
      if (mounted) setState(() => _pinFailure = failure);
      return false;
    } finally {
      if (mounted) setState(() => _pinning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final state = widget.state;
    final facility = state.facility;
    final progress = facility.setupProgress;
    final notifier = ref.read(ownerFacilityProvider(widget.id).notifier);
    final required = progress.required;
    final requiredDone = required.where(progress.isDone).length;
    final next = progress.next;
    final canSubmit = progress.canSubmit && state.canSubmit;
    final failure = state.failure ?? _pinFailure;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final (tone, note) = facilityStatusNote(
      l10n,
      facility,
      now: ref.watch(clockProvider)(),
      locale: locale,
    );
    final finished =
        state.justSubmitted ||
        facility.approvalStatus == ApprovalStatus.pending ||
        facility.approvalStatus == ApprovalStatus.approved;

    final Widget bottom;
    if (finished) {
      bottom = PrimaryButton(
        label: l10n.setupOpenFacility,
        onPressed: () => context.go(Routes.ownerFacility(widget.id)),
      );
    } else if (canSubmit) {
      bottom = PrimaryButton(
        label: l10n.setupSubmit,
        isLoading: state.isBusy,
        onPressed: state.isBusy ? null : notifier.submit,
      );
    } else if (next != null && state.canEdit) {
      bottom = PrimaryButton(
        label: l10n.setupContinue(setupStepTitle(l10n, next)),
        isLoading: _pinning,
        onPressed: _pinning ? null : () => _open(next),
      );
    } else {
      bottom = PrimaryButton(label: l10n.setupSubmit, onPressed: null);
    }

    return AppScaffold(
      title: l10n.setupTitle,
      scrollable: false,
      bottom: bottom,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(ownerFacilityProvider(widget.id)),
        child: ListView(
          children: [
            const Gap.md(),
            Text(facility.lot.name, style: text.h2),
            const Gap.xs(),
            Text(
              l10n.setupIntro,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            if (finished || !state.canEdit) ...[
              const Gap.md(),
              Semantics(
                liveRegion: true,
                child: AppBanner(
                  tone: state.justSubmitted ? StatusTone.success : tone,
                  message:
                      state.justSubmitted &&
                          facility.approvalStatus == ApprovalStatus.pending
                      ? l10n.facilitySubmitted
                      : note,
                ),
              ),
            ],
            if (failure != null) ...[
              const Gap.md(),
              AppBanner(
                tone: StatusTone.danger,
                message: facilityFailureText(l10n, failure),
              ),
            ],
            // Ready: what will be sent comes first, above the steps, so
            // Review and submit is seen without scrolling (Submit itself is
            // pinned below).
            if (canSubmit && !finished) ...[
              SectionHeader(l10n.setupStepReview),
              _Review(facility: facility),
            ],
            const Gap.lg(),
            if (required.isNotEmpty) ...[
              Text(
                l10n.setupProgress(requiredDone, required.length),
                style: text.body,
              ),
              const Gap.sm(),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: AppRadius.smallAll,
                  child: Container(
                    height: AppSize.progressBarHeight,
                    color: colors.surfaceSubtle,
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: requiredDone / required.length,
                      child: Container(color: colors.success.solid),
                    ),
                  ),
                ),
              ),
              const Gap.lg(),
            ],
            AppCard(
              child: Column(
                children: [
                  for (final (index, step) in SetupStep.values.indexed)
                    _StepRow(
                      number: index + 1,
                      title: setupStepTitle(l10n, step),
                      isRequired: progress.isRequired(step),
                      isDone: progress.isDone(step),
                      isNext: !finished && step == next,
                      busy: step == SetupStep.location && _pinning,
                      onTap: state.canEdit && !finished && !_pinning
                          ? () => _open(step)
                          : null,
                    ),
                ],
              ),
            ),
            if (!canSubmit || finished) ...[
              SectionHeader(l10n.setupStepReview),
              _Review(facility: facility),
            ],
            if (!finished && !canSubmit) ...[
              const Gap.sm(),
              Text(
                progress.missing.isEmpty
                    ? l10n.setupCannotSubmitYet
                    : l10n.setupStillNeeded(
                        progress.missing
                            .map((step) => setupStepTitle(l10n, step))
                            .join(', '),
                      ),
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
            ],
            const Gap.xl(),
          ],
        ),
      ),
    );
  }
}

/// One step: its number or tick, its name, required or not, and whether
/// it is done.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.title,
    required this.isRequired,
    required this.isDone,
    required this.isNext,
    required this.busy,
    required this.onTap,
  });

  final int number;
  final String title;
  final bool isRequired;
  final bool isDone;
  final bool isNext;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final kind = isRequired ? l10n.setupRequired : l10n.setupHelpsApproval;
    final status = isDone ? l10n.setupStepDone : l10n.setupStepToDo;

    return Semantics(
      button: onTap != null,
      label: l10n.setupStepLabel(number, title, kind, status),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppSize.listRowMinHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
            child: Row(
              children: [
                if (busy)
                  const SizedBox.square(
                    dimension: AppSize.iconSmall,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    isDone
                        ? Icons.check_circle
                        : isNext
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: AppSize.iconSmall,
                    color: isDone
                        ? colors.success.solid
                        : isNext
                        ? colors.primary
                        : colors.textSecondary,
                  ),
                const Gap.md(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.ownerStepHeading(number, title),
                        style: text.body.copyWith(
                          fontWeight: isNext
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                      Text(
                        kind,
                        style: text.bodySmall.copyWith(
                          color: isRequired
                              ? colors.textPrimary
                              : colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Gap.sm(),
                Text(
                  status,
                  style: text.bodySmall.copyWith(
                    color: isDone ? colors.success.solid : colors.textSecondary,
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right, color: colors.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What will be sent for approval, in a few lines.
class _Review extends StatelessWidget {
  const _Review({required this.facility});

  final OwnerParkingLot facility;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final lot = facility.lot;
    final secondary = text.bodySmall.copyWith(color: colors.textSecondary);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(lot.name, style: text.h3),
          const Gap.xs(),
          Text(
            '${lot.addressLine}, ${lot.city}, ${lot.state} ${lot.postalCode}',
            style: secondary,
          ),
          const Gap.sm(),
          Text(l10n.setupReviewPhotos(lot.photos.length), style: text.body),
          Text(
            lot.amenities.isEmpty
                ? l10n.setupReviewNoAmenities
                : lot.amenities.map((amenity) => amenity.name).join(' · '),
            style: text.body,
          ),
          Text(l10n.setupReviewGates(lot.gates.length), style: text.body),
          if (lot.pools.isEmpty)
            Text(l10n.facilityNoSpaces, style: text.body)
          else
            for (final pool in lot.pools)
              Text(
                '${pool.vehicleType.name} · ${l10n.lotSpaces(pool.capacity)}',
                style: text.body,
              ),
          Text(
            lot.operatingHours.length == 7
                ? l10n.setupReviewHoursSet
                : l10n.facilityNoHours,
            style: text.body,
          ),
        ],
      ),
    );
  }
}

/// The Photos step: the facility's photos, added, ordered and removed.
class FacilityPhotosScreen extends StatelessWidget {
  const FacilityPhotosScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _FacilityLoader(
      id: id,
      title: l10n.photosTitle,
      data: (state) => AppScaffold(
        title: l10n.photosTitle,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Gap.md(),
            AppBanner(tone: StatusTone.info, message: l10n.setupPhotosNote),
            if (state.failure case final failure?) ...[
              const Gap.md(),
              AppBanner(
                tone: StatusTone.danger,
                message: facilityFailureText(l10n, failure),
              ),
            ],
            if (state.canEdit)
              FacilityPhotoManager(id: id, state: state)
            else ...[
              const Gap.md(),
              Text(l10n.errFacilityUnderReview, style: context.text.body),
            ],
            const Gap.xl(),
          ],
        ),
        bottom: SetupStepExitButton(facilityId: id, step: SetupStep.photos),
      ),
    );
  }
}

/// The Rates step: the vehicle types the facility takes, with their spaces
/// and rates; each opens the existing pool form.
class FacilityRatesScreen extends StatelessWidget {
  const FacilityRatesScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _FacilityLoader(
      id: id,
      title: l10n.setupStepRates,
      data: (state) {
        final text = context.text;
        final colors = context.colors;
        final pools = state.facility.lot.pools;
        return AppScaffold(
          title: l10n.setupStepRates,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Gap.md(),
              Text(
                l10n.setupRatesIntro,
                style: text.bodySmall.copyWith(color: colors.textSecondary),
              ),
              const Gap.md(),
              if (pools.isEmpty)
                Text(
                  l10n.facilityNoSpaces,
                  style: text.body.copyWith(color: colors.textSecondary),
                ),
              for (final (index, pool) in pools.indexed) ...[
                if (index > 0) const Gap.md(),
                Semantics(
                  button: state.canEdit,
                  child: AppCard(
                    onTap: state.canEdit
                        ? () => context.push(
                            Routes.ownerFacilityPool(id, poolId: pool.id),
                          )
                        : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(pool.vehicleType.name, style: text.h3),
                        Text(
                          l10n.lotSpaces(pool.capacity),
                          style: text.bodySmall.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        for (final rate in pool.rates)
                          Text(switch (rate.rateType) {
                            RateType.hourly => l10n.pricePerHour(
                              formatMoney(rate.price),
                            ),
                            RateType.daily => l10n.pricePerDay(
                              formatMoney(rate.price),
                            ),
                            RateType.unknown => formatMoney(rate.price),
                          }, style: text.bodySmall),
                      ],
                    ),
                  ),
                ),
              ],
              if (state.canEdit) ...[
                const Gap.lg(),
                SecondaryButton(
                  label: l10n.facilityAddVehicle,
                  onPressed: () => context.push(Routes.ownerFacilityPool(id)),
                ),
              ],
              const Gap.xl(),
            ],
          ),
          bottom: SetupStepExitButton(facilityId: id, step: SetupStep.rates),
        );
      },
    );
  }
}

/// The way out of a set-up step that collects several things (photos,
/// gates, rates): once the API counts the step done, Continue goes on to
/// the next step still to do; until then, back to the set-up.
class SetupStepExitButton extends ConsumerWidget {
  const SetupStepExitButton({
    required this.facilityId,
    required this.step,
    super.key,
  });

  final String facilityId;
  final SetupStep step;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(ownerFacilityProvider(facilityId)).valueOrNull;
    final done = state?.facility.setupProgress.isDone(step) ?? false;
    return done
        ? PrimaryButton(
            label: l10n.setupNextStep,
            onPressed: () => context.pop(true),
          )
        : PrimaryButton(
            label: l10n.setupBackToSteps,
            onPressed: () => context.pop(),
          );
  }
}
