import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_filter_chip.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/data/models/parking_lot_input.dart';
import 'package:app/features/owner/data/models/parking_lot_options.dart';
import 'package:app/features/owner/state/facility_setup_notifiers.dart';
import 'package:app/features/owner/state/owner_facility_notifier.dart';
import 'package:app/features/owner/ui/facility_form_screen.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/features/owner/ui/owner_documents_section.dart';
import 'package:app/features/parking_lot/data/models/amenity.dart';
import 'package:app/features/parking_lot/ui/facility_extras.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The Amenities step: what the facility offers, and for each one offered,
/// up to [maxAmenityPhotos] photos of it.
class AmenitiesStepScreen extends ConsumerWidget {
  const AmenitiesStepScreen({required this.id, super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final options = ref.watch(facilityOptionsProvider);
    final facility = ref.watch(ownerFacilityProvider(id));

    final error = options.error ?? facility.error;
    if (error != null) {
      final failure = error is ApiException
          ? error
          : const ApiException(code: ApiErrorCode.unknown);
      return AppScaffold(
        title: l10n.setupStepAmenities,
        body: Center(
          child: ErrorState(
            failure: failure,
            message: ownerAccessText(l10n, failure),
            onRetry: () => ref
              ..invalidate(facilityOptionsProvider)
              ..invalidate(ownerFacilityProvider(id)),
          ),
        ),
      );
    }
    final loadedOptions = options.valueOrNull;
    final state = facility.valueOrNull;
    if (loadedOptions == null || state == null) {
      return AppScaffold(
        title: l10n.setupStepAmenities,
        body: const Column(children: [Gap.lg(), SkeletonCard()]),
      );
    }
    return _AmenitiesForm(
      options: loadedOptions,
      facility: state.facility,
      canEdit: state.canEdit,
    );
  }
}

class _AmenitiesForm extends ConsumerStatefulWidget {
  const _AmenitiesForm({
    required this.options,
    required this.facility,
    required this.canEdit,
  });

  final ParkingLotOptions options;
  final OwnerParkingLot facility;
  final bool canEdit;

  @override
  ConsumerState<_AmenitiesForm> createState() => _AmenitiesFormState();
}

class _AmenitiesFormState extends ConsumerState<_AmenitiesForm> {
  late Set<String> _chosen;
  bool _saving = false;
  ApiException? _failure;

  Set<String> get _saved => {
    for (final amenity in widget.facility.lot.amenities) amenity.code,
  };

  bool get _isDirty =>
      _chosen.length != _saved.length || !_chosen.containsAll(_saved);

  @override
  void initState() {
    super.initState();
    _chosen = _saved;
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failure = null;
    });
    try {
      await ref
          .read(ownerFacilityProvider(widget.facility.lot.id).notifier)
          .saveDetails(ParkingLotInput(amenities: _chosen.toList()));
    } on ApiException catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final lot = widget.facility.lot;
    final failure = _failure;
    final offered = [
      for (final amenity in lot.amenities)
        if (_chosen.contains(amenity.code)) amenity,
    ];

    return AppScaffold(
      title: l10n.setupStepAmenities,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          Text(
            l10n.setupAmenitiesIntro,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          const Gap.md(),
          if (widget.options.amenities.isEmpty)
            Text(
              l10n.setupAmenitiesNone,
              style: text.body.copyWith(color: colors.textSecondary),
            )
          else
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final amenity in widget.options.amenities)
                  AppFilterChip(
                    label: amenity.name,
                    isSelected: _chosen.contains(amenity.code),
                    onPressed: _saving || !widget.canEdit
                        ? null
                        : () => setState(() {
                            if (!_chosen.remove(amenity.code)) {
                              _chosen.add(amenity.code);
                            }
                          }),
                  ),
              ],
            ),
          if (failure != null) ...[
            const Gap.md(),
            AppBanner(
              tone: StatusTone.danger,
              message: facilityFailureText(l10n, failure),
            ),
          ],
          if (_isDirty) ...[
            const Gap.md(),
            Text(
              l10n.setupAmenitiesSaveFirst,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          ],
          for (final amenity in offered) ...[
            SectionHeader(l10n.setupAmenityPhotosTitle(amenity.name)),
            _AmenityPhotos(
              facilityId: lot.id,
              amenity: amenity,
              canEdit: widget.canEdit,
            ),
          ],
          const Gap.xl(),
        ],
      ),
      bottom: _isDirty
          ? PrimaryButton(
              label: l10n.setupSaveAmenities,
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            )
          : PrimaryButton(
              label: l10n.setupBackToSteps,
              onPressed: () => context.pop(),
            ),
    );
  }
}

/// The photos of one amenity: thumbnails with Remove, and Add photo until
/// the most allowed.
class _AmenityPhotos extends ConsumerWidget {
  const _AmenityPhotos({
    required this.facilityId,
    required this.amenity,
    required this.canEdit,
  });

  final String facilityId;
  final Amenity amenity;
  final bool canEdit;

  static const _extensions = ['jpg', 'jpeg', 'png', 'webp'];

  AmenityRef get _ref => (facilityId: facilityId, code: amenity.code);

  Future<void> _add(WidgetRef ref) async {
    final notifier = ref.read(amenityPhotosProvider(_ref).notifier);
    final PickedFile? file;
    try {
      file = await ref
          .read(filePickerServiceProvider)
          .pick(extensions: _extensions, images: true);
    } on PickException catch (error) {
      notifier.pickFailed(error.problem);
      return;
    }
    if (file == null) return;
    await notifier.add(file);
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
      await ref.read(amenityPhotosProvider(_ref).notifier).remove(photoId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final photos = ref.watch(amenityPhotosProvider(_ref));

    if (photos case AsyncError(:final error) when !photos.hasValue) {
      return ErrorState(
        failure: error is ApiException
            ? error
            : const ApiException(code: ApiErrorCode.unknown),
        onRetry: () => ref.invalidate(amenityPhotosProvider(_ref)),
      );
    }
    final state = photos.valueOrNull;
    if (state == null) return const Skeleton(height: AppSize.photoThumbHeight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.setupAmenityPhotosCount(state.photos.length, maxAmenityPhotos),
          style: text.bodySmall.copyWith(color: colors.textSecondary),
        ),
        const Gap.sm(),
        if (state.problem case final problem?) ...[
          AppBanner(
            tone: StatusTone.danger,
            message: pickProblemText(l10n, problem, photo: true),
          ),
          const Gap.sm(),
        ],
        if (state.failure case final failure?) ...[
          AppBanner(tone: StatusTone.danger, message: l10n.describe(failure)),
          const Gap.sm(),
        ],
        Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final (index, photo) in state.photos.indexed)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PhotoThumb(
                    url: photo.url,
                    label: l10n.amenityPhotoOf(
                      amenity.name,
                      index + 1,
                      state.photos.length,
                    ),
                  ),
                  if (canEdit)
                    IconButton(
                      tooltip: l10n.photoRemove,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: state.isBusy
                          ? null
                          : () => _remove(context, ref, photo.id),
                    ),
                ],
              ),
          ],
        ),
        if (canEdit && !state.isFull)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: l10n.photoAdd,
              onPressed: state.isBusy ? null : () => _add(ref),
            ),
          ),
        if (state.isBusy)
          Semantics(
            label: l10n.setupUploading,
            child: const LinearProgressIndicator(),
          ),
      ],
    );
  }
}
