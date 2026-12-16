import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/gate/ui/walk_in_panel.dart';
import 'package:app/features/owner/data/models/approval_status.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/state/owner_documents_notifier.dart';
import 'package:app/features/owner/state/owner_facility_notifier.dart';
import 'package:app/features/owner/ui/attendants_section.dart';
import 'package:app/features/owner/ui/facility_form_screen.dart';
import 'package:app/features/owner/ui/facility_standing.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/features/owner/ui/owner_documents_section.dart';
import 'package:app/features/owner/ui/photo_capture.dart';
import 'package:app/features/parking_lot/data/models/rate_type.dart';
import 'package:app/features/parking_lot/ui/facility_extras.dart';
import 'package:app/features/parking_lot/ui/photo_strip.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// One facility: where it stands in review, and the three things that
/// make it bookable: details, spaces with rates, and opening hours.
class FacilityScreen extends ConsumerWidget {
  const FacilityScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = ownerFacilityProvider(id);
    final details = ref.watch(provider);

    return details.when(
      loading: () => AppScaffold(
        title: l10n.ownerTabFacilities,
        body: const Column(
          children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
        ),
      ),
      error: (error, _) {
        final failure = error is ApiException
            ? error
            : const ApiException(code: ApiErrorCode.unknown);
        return AppScaffold(
          title: l10n.ownerTabFacilities,
          body: Center(
            child: ErrorState(
              failure: failure,
              message: ownerAccessText(l10n, failure),
              onRetry: () => ref.invalidate(provider),
            ),
          ),
        );
      },
      data: (state) {
        final facility = state.facility;
        final lot = facility.lot;
        final text = context.text;
        final colors = context.colors;
        final locale = Localizations.localeOf(context).toLanguageTag();
        final failure = state.failure;
        final (tone, note) = facilityStatusNote(
          l10n,
          facility,
          now: ref.watch(clockProvider)(),
          locale: locale,
        );
        final hours = [...lot.operatingHours]
          ..sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));

        String describeDay(int index) {
          final day = hours[index];
          final opens = day.opensAt;
          final closes = day.closesAt;
          if (day.isClosed || opens == null || closes == null) {
            return l10n.lotClosed;
          }
          if (opens.startsWith('00:00') && closes.startsWith('24:00')) {
            return l10n.lotOpen24;
          }
          return l10n.lotHoursRange(
            FacilityTime.clock(opens, locale),
            FacilityTime.clock(closes, locale),
          );
        }

        return AppScaffold(
          title: lot.name,
          scrollable: false,
          bottom: state.canSubmit
              ? PrimaryButton(
                  label: l10n.facilitySubmit,
                  isLoading: state.isBusy,
                  onPressed: ref.read(provider.notifier).submit,
                )
              : null,
          // The status and any refusal stay in view while the sections
          // below scroll, so the result of "Submit" is never off screen.
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Gap.md(),
              AppBanner(
                tone: state.justSubmitted ? StatusTone.success : tone,
                // Approval can be immediate: then say it is live.
                message:
                    state.justSubmitted &&
                        facility.approvalStatus == ApprovalStatus.pending
                    ? l10n.facilitySubmitted
                    : note,
              ),
              if (failure != null) ...[
                const Gap.sm(),
                AppBanner(
                  tone: StatusTone.danger,
                  message: facilityFailureText(l10n, failure),
                ),
              ],
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(provider);
                    if (state.canPause) refreshWalkIns(ref, id);
                  },
                  child: ListView(
                    children: [
                      // A live facility: the gate comes first, with how
                      // full it is and walk-ins in and out.
                      if (state.canPause) ...[
                        const Gap.md(),
                        WalkInPanel(lotId: id),
                      ],
                      if (!state.canEdit && lot.photos.isNotEmpty) ...[
                        const Gap.md(),
                        PhotoStrip(photos: lot.photos),
                      ],
                      _Section(
                        title: l10n.facilityDetails,
                        action: state.canEdit ? l10n.facilityEdit : null,
                        onAction: () =>
                            context.push(Routes.ownerFacilityEdit(id)),
                      ),
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${lot.addressLine}, ${lot.city} ${lot.postalCode}',
                              style: text.body,
                            ),
                            if (lot.amenities.isNotEmpty) ...[
                              const Gap.sm(),
                              AmenityList(amenities: lot.amenities),
                            ],
                          ],
                        ),
                      ),
                      _Section(
                        title: l10n.facilitySpaces,
                        action: state.canEdit ? l10n.facilityAddVehicle : null,
                        onAction: () =>
                            context.push(Routes.ownerFacilityPool(id)),
                      ),
                      if (lot.pools.isEmpty)
                        Text(
                          l10n.facilityNoSpaces,
                          style: text.body.copyWith(
                            color: colors.textSecondary,
                          ),
                        )
                      else
                        for (final (index, pool) in lot.pools.indexed) ...[
                          if (index > 0) const Gap.md(),
                          Semantics(
                            button: state.canEdit,
                            child: AppCard(
                              onTap: state.canEdit
                                  ? () => context.push(
                                      Routes.ownerFacilityPool(
                                        id,
                                        poolId: pool.id,
                                      ),
                                    )
                                  : null,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          pool.vehicleType.name,
                                          style: text.h3,
                                        ),
                                      ),
                                      Expanded(
                                        child: Text(
                                          l10n.lotSpaces(pool.capacity),
                                          textAlign: TextAlign.end,
                                          style: text.bodySmall.copyWith(
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  for (final rate in pool.rates) ...[
                                    const Gap.xs(),
                                    Text(switch (rate.rateType) {
                                      RateType.hourly => l10n.pricePerHour(
                                        formatMoney(rate.price),
                                      ),
                                      RateType.daily => l10n.pricePerDay(
                                        formatMoney(rate.price),
                                      ),
                                      RateType.unknown => formatMoney(
                                        rate.price,
                                      ),
                                    }, style: text.bodySmall),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      _Section(
                        title: l10n.lotHours,
                        action: state.canEdit ? l10n.facilityEdit : null,
                        onAction: () =>
                            context.push(Routes.ownerFacilityHours(id)),
                      ),
                      if (hours.isEmpty)
                        Text(
                          l10n.facilityNoHours,
                          style: text.body.copyWith(
                            color: colors.textSecondary,
                          ),
                        )
                      else
                        AppCard(
                          child: Column(
                            children: [
                              for (var i = 0; i < hours.length; i++) ...[
                                if (i > 0) const Gap.sm(),
                                MergeSemantics(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          FacilityTime.weekday(
                                            hours[i].dayOfWeek,
                                            locale,
                                          ),
                                          style: text.bodySmall,
                                        ),
                                      ),
                                      // Wraps with large text instead
                                      // of running off the card.
                                      Expanded(
                                        flex: 2,
                                        child: Text(
                                          describeDay(i),
                                          textAlign: TextAlign.end,
                                          style: text.bodySmall.copyWith(
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      _Section(
                        title: l10n.gatesTitle,
                        action: state.canEdit ? l10n.gatesManage : null,
                        onAction: () =>
                            context.push(Routes.ownerFacilityGates(id)),
                      ),
                      if (lot.gates.isEmpty)
                        Text(
                          l10n.gatesEmptyBody,
                          style: text.body.copyWith(
                            color: colors.textSecondary,
                          ),
                        )
                      else
                        GateList(gates: lot.gates),
                      if (state.canEdit)
                        FacilityPhotoManager(id: id, state: state),
                      // Sent before the facility is submitted: it is one
                      // of the things checked for approval.
                      if (facility.approvalStatus != ApprovalStatus.approved)
                        _PropertyDocuments(id: id, canAdd: state.canSubmit),
                      // Until the facility is live: what is done, what is
                      // missing, and a tap straight to the next step.
                      if (facility.approvalStatus !=
                          ApprovalStatus.approved) ...[
                        const Gap.xl(),
                        _GoLiveChecklist(
                          facility: facility,
                          canEdit: state.canEdit,
                        ),
                        if (state.canSubmit) ...[
                          const Gap.md(),
                          SecondaryButton(
                            label: l10n.setupOpen,
                            onPressed: () =>
                                context.push(Routes.ownerFacilitySetup(id)),
                          ),
                        ],
                      ],
                      if (state.canPause) AttendantsSection(facilityId: id),
                      if (state.canPause) ...[
                        const Gap.xl(),
                        if (facility.isPaused)
                          SecondaryButton(
                            label: l10n.facilityResume,
                            isLoading: state.isBusy,
                            onPressed: () => ref
                                .read(provider.notifier)
                                .setPaused(paused: false),
                          )
                        else
                          SecondaryButton(
                            label: l10n.facilityPause,
                            isLoading: state.isBusy,
                            onPressed: () => _confirmPause(context, ref, id),
                          ),
                      ],
                      if (state.canDelete) ...[
                        const Gap.xl(),
                        Center(
                          child: TextAction(
                            label: l10n.facilityDelete,
                            onPressed: state.isBusy
                                ? null
                                : () => _confirmDelete(context, ref, id),
                          ),
                        ),
                      ],
                      const Gap.xl(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  final l10n = context.l10n;
  final confirmed = await showConfirmDialog(
    context,
    title: l10n.facilityDeleteTitle,
    body: l10n.facilityDeleteBody,
    confirmLabel: l10n.facilityDelete,
    cancelLabel: l10n.actionCancel,
    isDestructive: true,
  );
  if (!confirmed) return;
  final deleted = await ref.read(ownerFacilityProvider(id).notifier).delete();
  if (deleted && context.mounted) context.pop();
}

Future<void> _confirmPause(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  final l10n = context.l10n;
  final confirmed = await showConfirmDialog(
    context,
    title: l10n.facilityPauseTitle,
    body: l10n.facilityPauseBody,
    confirmLabel: l10n.facilityPause,
    cancelLabel: l10n.actionCancel,
  );
  if (confirmed) {
    await ref.read(ownerFacilityProvider(id).notifier).setPaused(paused: true);
  }
}

/// The documents that show the owner may list this facility, such as a
/// sale deed or a rent agreement.
class _PropertyDocuments extends ConsumerWidget {
  const _PropertyDocuments({required this.id, required this.canAdd});

  final String id;
  final bool canAdd;

  static List<OwnerDocument> of(
    List<OwnerDocument> documents,
    String facilityId,
  ) => [
    for (final document in documents)
      if (document.type == OwnerDocumentType.property &&
          document.parkingLotId == facilityId)
        document,
  ];

  Future<void> _add(WidgetRef ref) async {
    final notifier = ref.read(ownerDocumentsProvider.notifier);
    final PickedFile? file;
    try {
      file = await ref
          .read(filePickerServiceProvider)
          .pick(extensions: const ['pdf', 'jpg', 'jpeg', 'png']);
    } on PickException catch (error) {
      notifier.pickFailed(error.problem);
      return;
    }
    if (file == null) return;
    await notifier.upload(OwnerDocumentType.property, file, parkingLotId: id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final documents = ref.watch(ownerDocumentsProvider);
    final state = documents.valueOrNull;
    final busy = state?.isBusy ?? true;
    final mine = of(state?.documents ?? const <OwnerDocument>[], id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: l10n.propertyDocumentTitle,
          action: canAdd && !busy ? l10n.propertyDocumentAdd : null,
          onAction: () => _add(ref),
        ),
        Text(
          l10n.propertyDocumentHint,
          style: text.bodySmall.copyWith(color: colors.textSecondary),
        ),
        const Gap.sm(),
        if (documents case AsyncError(:final error)) ...[
          ErrorState(
            failure: error is ApiException
                ? error
                : const ApiException(code: ApiErrorCode.unknown),
            onRetry: () => ref.invalidate(ownerDocumentsProvider),
          ),
        ] else if (state == null)
          const SkeletonCard()
        else ...[
          if (state.problem case final problem?) ...[
            AppBanner(
              tone: StatusTone.danger,
              message: pickProblemText(l10n, problem),
            ),
            const Gap.sm(),
          ],
          if (state.failure case final failure?) ...[
            AppBanner(tone: StatusTone.danger, message: l10n.describe(failure)),
            const Gap.sm(),
          ],
          if (state.isBusy)
            const SkeletonCard()
          else if (mine.isEmpty)
            Text(
              l10n.propertyDocumentEmpty,
              style: text.body.copyWith(color: colors.textSecondary),
            ),
          for (final document in mine) ...[
            const Gap.sm(),
            AppCard(
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.description_outlined,
                      color: colors.primary,
                    ),
                  ),
                  const Gap.md(),
                  Expanded(
                    child: Text(
                      document.fileName ?? document.documentNumber ?? '',
                      style: text.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// The photos needed before a facility can be submitted. A guide only:
/// the API decides whether there are enough.
const _minimumPhotos = 3;

/// The facility's photos while it can be edited: add, put in order, remove.
class FacilityPhotoManager extends ConsumerWidget {
  const FacilityPhotoManager({
    required this.id,
    required this.state,
    super.key,
  });

  final String id;
  final OwnerFacilityState state;

  /// The camera only, never the gallery: the photo is stamped with where
  /// and when it was taken, and sent at once.
  Future<void> _add(WidgetRef ref) async {
    final notifier = ref.read(ownerFacilityProvider(id).notifier);
    final photo = await takeFacilityPhoto(
      ref,
      onProblem: notifier.photoCaptureFailed,
    );
    if (photo == null) return;
    await notifier.addPhoto(photo);
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    String photoId,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.photoRemoveTitle,
      body: l10n.photoRemoveBody,
      confirmLabel: l10n.photoRemove,
      cancelLabel: l10n.actionCancel,
      isDestructive: true,
    );
    if (confirmed) {
      await ref.read(ownerFacilityProvider(id).notifier).removePhoto(photoId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final photos = state.facility.lot.photos;
    final notifier = ref.read(ownerFacilityProvider(id).notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Section(
          title: l10n.photosTitle,
          action: state.isBusy ? null : l10n.photoAdd,
          onAction: () => _add(ref),
        ),
        Text(
          l10n.photosMinimum(photos.length),
          style: text.bodySmall.copyWith(
            color: photos.length < _minimumPhotos
                ? colors.warning.solid
                : colors.textSecondary,
          ),
        ),
        const Gap.xs(),
        Text(
          l10n.photosHint,
          style: text.bodySmall.copyWith(color: colors.textSecondary),
        ),
        const Gap.sm(),
        if (state.photoProblem case final problem?)
          CaptureProblemBanner(problem: problem),
        if (state.isBusy)
          Semantics(
            label: l10n.setupUploading,
            child: const LinearProgressIndicator(),
          ),
        if (photos.isEmpty)
          Text(
            l10n.photosEmpty,
            style: text.body.copyWith(color: colors.textSecondary),
          ),
        for (final (index, photo) in photos.indexed) ...[
          if (index > 0) const Gap.sm(),
          AppCard(
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.small),
                  child: SizedBox(
                    width: AppSize.photoThumbWidth,
                    height: AppSize.photoThumbHeight,
                    child: Image.network(
                      photo.url,
                      fit: BoxFit.cover,
                      semanticLabel: l10n.lotPhoto(index + 1, photos.length),
                      errorBuilder: (context, _, _) => ColoredBox(
                        color: colors.surfaceSubtle,
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const Gap.md(),
                Expanded(
                  child: Text(
                    l10n.lotPhoto(index + 1, photos.length),
                    style: text.body,
                  ),
                ),
                IconButton(
                  tooltip: l10n.photoMoveEarlier,
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: state.isBusy || index == 0
                      ? null
                      : () => notifier.movePhoto(photo.id, -1),
                ),
                IconButton(
                  tooltip: l10n.photoMoveLater,
                  icon: const Icon(Icons.arrow_downward),
                  onPressed: state.isBusy || index == photos.length - 1
                      ? null
                      : () => notifier.movePhoto(photo.id, 1),
                ),
                IconButton(
                  tooltip: l10n.photoRemove,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: state.isBusy
                      ? null
                      : () => _remove(context, ref, photo.id),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final action = this.action;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: SectionHeader(title)),
        if (action != null)
          // Up to half the row, kept at its end.
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              heightFactor: 1,
              child: TextAction(label: action, onPressed: onAction),
            ),
          ),
      ],
    );
  }
}

/// "Get your parking live": each thing a facility needs before customers
/// can book it, with the next missing one highlighted and one tap away.
class _GoLiveChecklist extends ConsumerWidget {
  const _GoLiveChecklist({required this.facility, required this.canEdit});

  final OwnerParkingLot facility;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.colors;
    final lot = facility.lot;
    final id = lot.id;
    final submitted = facility.approvalStatus == ApprovalStatus.pending;

    final items = <(String, bool, String?)>[
      (l10n.goLiveDetails, true, null),
      (l10n.goLiveSpaces, lot.pools.isNotEmpty, Routes.ownerFacilityPool(id)),
      (
        l10n.goLivePrices,
        lot.pools.isNotEmpty &&
            lot.pools.every((pool) => pool.rates.isNotEmpty),
        lot.pools.isEmpty
            ? Routes.ownerFacilityPool(id)
            : Routes.ownerFacilityPool(id, poolId: lot.pools.first.id),
      ),
      (
        l10n.goLiveHours,
        lot.operatingHours.isNotEmpty,
        Routes.ownerFacilityHours(id),
      ),
      (l10n.goLivePhotos, lot.photos.length >= _minimumPhotos, null),
      (
        l10n.goLiveProperty,
        _PropertyDocuments.of(
          ref.watch(ownerDocumentsProvider).valueOrNull?.documents ??
              const <OwnerDocument>[],
          id,
        ).isNotEmpty,
        null,
      ),
      (l10n.goLiveSubmit, submitted, null),
    ];
    final done = items.where((item) => item.$2).length;
    final nextIndex = items.indexWhere((item) => !item.$2);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.goLiveTitle, style: context.text.h3),
          const Gap.xs(),
          Text(
            submitted
                ? l10n.goLiveWaiting
                : l10n.goLiveProgress(done, items.length),
            style: context.text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          const Gap.sm(),
          // A plain bar (not a progress indicator: nothing is loading).
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: AppRadius.smallAll,
              child: Container(
                height: AppSize.progressBarHeight,
                color: colors.surfaceSubtle,
                alignment: AlignmentDirectional.centerStart,
                child: FractionallySizedBox(
                  widthFactor: done / items.length,
                  child: Container(color: colors.success.solid),
                ),
              ),
            ),
          ),
          const Gap.md(),
          for (final (index, (label, isDone, route)) in items.indexed)
            InkWell(
              onTap: !isDone && route != null && canEdit
                  ? () => context.push(route)
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
                child: Row(
                  children: [
                    Icon(
                      isDone
                          ? Icons.check_circle
                          : index == nextIndex
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: AppSize.iconSmall,
                      color: isDone
                          ? colors.success.solid
                          : index == nextIndex
                          ? colors.primary
                          : colors.textSecondary,
                    ),
                    const Gap.md(),
                    Expanded(
                      child: Text(
                        label,
                        style: context.text.body.copyWith(
                          fontWeight: index == nextIndex
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (!isDone && route != null && canEdit)
                      Icon(Icons.chevron_right, color: colors.textSecondary),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
