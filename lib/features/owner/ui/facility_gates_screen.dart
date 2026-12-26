import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/files/located_photo.dart';
import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_filter_chip.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/confirm_dialog.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/submit_error_banner.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/data/models/setup_progress.dart';
import 'package:app/features/owner/state/facility_setup_notifiers.dart';
import 'package:app/features/owner/state/owner_facility_notifier.dart';
import 'package:app/features/owner/ui/facility_form_screen.dart';
import 'package:app/features/owner/ui/facility_setup_screen.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/features/owner/ui/photo_capture.dart';
import 'package:app/features/parking_lot/data/models/facility_gate.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:app/features/parking_lot/ui/facility_extras.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// The words for a refused change to a gate.
String gateFailureText(AppLocalizations l10n, ApiException failure) =>
    switch (failure.code) {
      ApiErrorCode.parkingLotIncomplete => l10n.gateLastCannotRemove,
      _ => facilityFailureText(l10n, failure),
    };

/// The Gates step: where vehicles come in and go out. At least one is
/// needed before the facility can be submitted.
class FacilityGatesScreen extends ConsumerWidget {
  const FacilityGatesScreen({required this.id, super.key});

  final String id;

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    FacilityGate gate,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context,
      title: l10n.gateRemoveTitle(gate.name),
      body: l10n.gateRemoveBody,
      confirmLabel: l10n.gateRemove,
      cancelLabel: l10n.actionCancel,
      isDestructive: true,
    );
    if (confirmed) {
      await ref.read(facilityGatesProvider(id).notifier).remove(gate.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final gates = ref.watch(facilityGatesProvider(id));
    final canEdit =
        ref.watch(ownerFacilityProvider(id)).valueOrNull?.canEdit ?? false;

    if (gates case AsyncError(:final error) when !gates.hasValue) {
      final failure = error is ApiException
          ? error
          : const ApiException(code: ApiErrorCode.unknown);
      return AppScaffold(
        title: l10n.gatesTitle,
        body: Center(
          child: ErrorState(
            failure: failure,
            message: ownerAccessText(l10n, failure),
            onRetry: () => ref.invalidate(facilityGatesProvider(id)),
          ),
        ),
      );
    }
    final state = gates.valueOrNull;
    if (state == null) {
      return AppScaffold(
        title: l10n.gatesTitle,
        body: const Column(
          children: [Gap.lg(), SkeletonCard(), Gap.md(), SkeletonCard()],
        ),
      );
    }

    final text = context.text;
    final colors = context.colors;
    void add() => context.push(Routes.ownerFacilityGate(id));

    return AppScaffold(
      title: l10n.gatesTitle,
      scrollable: false,
      bottom: SetupStepExitButton(facilityId: id, step: SetupStep.gates),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(facilityGatesProvider(id)),
        child: ListView(
          children: [
            const Gap.md(),
            Text(
              l10n.gatesIntro,
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
            if (state.failure case final failure?) ...[
              const Gap.md(),
              SubmitErrorBanner(message: gateFailureText(l10n, failure)),
            ],
            const Gap.md(),
            if (state.gates.isEmpty)
              EmptyState(
                icon: Icons.door_sliding_outlined,
                title: l10n.gatesEmptyTitle,
                body: l10n.gatesEmptyBody,
                action: canEdit
                    ? SecondaryButton(label: l10n.gateAdd, onPressed: add)
                    : null,
              )
            else ...[
              for (final (index, gate) in state.gates.indexed) ...[
                if (index > 0) const Gap.sm(),
                AppCard(
                  onTap: canEdit
                      ? () => context.push(
                          Routes.ownerFacilityGate(id, gateId: gate.id),
                        )
                      : null,
                  child: Row(
                    children: [
                      if (gate.photoUrl case final url?)
                        PhotoThumb(url: url, label: l10n.gatePhotoOf(gate.name))
                      else
                        ExcludeSemantics(
                          child: Icon(
                            Icons.door_sliding_outlined,
                            color: colors.textSecondary,
                          ),
                        ),
                      const Gap.md(),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(gate.name, style: text.body),
                            Text(
                              gateTypeText(l10n, gate.type),
                              style: text.bodySmall.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canEdit)
                        IconButton(
                          tooltip: l10n.gateRemove,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: state.isBusy
                              ? null
                              : () => _remove(context, ref, gate),
                        ),
                    ],
                  ),
                ),
              ],
              if (canEdit) ...[
                const Gap.lg(),
                if (state.isFull)
                  Text(
                    l10n.gatesFull(maxGates),
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  )
                else
                  SecondaryButton(label: l10n.gateAdd, onPressed: add),
              ],
            ],
            const Gap.xl(),
          ],
        ),
      ),
    );
  }
}

/// Adding a gate, or editing one: its name, what it is for, its pin on the
/// map (opened on the facility) and an optional photo.
class GateFormScreen extends ConsumerWidget {
  const GateFormScreen({required this.facilityId, this.gateId, super.key});

  final String facilityId;
  final String? gateId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final title = gateId == null ? l10n.gateAdd : l10n.gateEdit;
    final gates = ref.watch(facilityGatesProvider(facilityId));
    final facility = ref.watch(ownerFacilityProvider(facilityId));

    final error = gates.hasValue ? facility.error : gates.error;
    if (error != null) {
      final failure = error is ApiException
          ? error
          : const ApiException(code: ApiErrorCode.unknown);
      return AppScaffold(
        title: title,
        body: Center(
          child: ErrorState(
            failure: failure,
            message: ownerAccessText(l10n, failure),
            onRetry: () => ref
              ..invalidate(facilityGatesProvider(facilityId))
              ..invalidate(ownerFacilityProvider(facilityId)),
          ),
        ),
      );
    }
    final list = gates.valueOrNull;
    final lot = facility.valueOrNull?.facility;
    if (list == null || lot == null) {
      return AppScaffold(
        title: title,
        body: const Column(children: [Gap.lg(), SkeletonCard()]),
      );
    }
    final gate = list.gates.where((gate) => gate.id == gateId).firstOrNull;
    if (gateId != null && gate == null) {
      return AppScaffold(
        title: title,
        body: EmptyState(
          icon: Icons.door_sliding_outlined,
          title: l10n.gateGoneTitle,
          body: l10n.gateGoneBody,
        ),
      );
    }
    return _GateForm(title: title, facility: lot, gate: gate);
  }
}

class _GateForm extends ConsumerStatefulWidget {
  const _GateForm({required this.title, required this.facility, this.gate});

  final String title;
  final OwnerParkingLot facility;
  final FacilityGate? gate;

  @override
  ConsumerState<_GateForm> createState() => _GateFormState();
}

class _GateFormState extends ConsumerState<_GateForm> {
  static const _maxName = 60;
  late final TextEditingController _name;
  GateType? _type;
  double? _latitude;
  double? _longitude;
  LocatedPhoto? _photo;
  CaptureProblem? _photoProblem;
  bool _removePhoto = false;
  bool _saving = false;
  bool _checked = false;
  Map<String, String> _apiErrors = const {};
  ApiException? _failure;

  @override
  void initState() {
    super.initState();
    final gate = widget.gate;
    _name = TextEditingController(text: gate?.name);
    _type = gate?.type == GateType.unknown ? null : gate?.type;
    _latitude = gate?.latitude;
    _longitude = gate?.longitude;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Map<String, String> _errors(AppLocalizations l10n) => {
    if (_checked && _name.text.trim().isEmpty) 'name': l10n.facilityRequired,
    if (_checked && _type == null) 'type': l10n.gateTypeRequired,
    if (_checked && (_latitude == null || _longitude == null))
      'location': l10n.gateLocationRequired,
    ..._apiErrors,
  };

  Future<void> _pin() async {
    final lot = widget.facility.lot;
    final latitude = _latitude;
    final longitude = _longitude;
    final picked = await pickLocationOnMap(
      context,
      start: latitude != null && longitude != null
          ? (latitude: latitude, longitude: longitude)
          : (latitude: lot.latitude, longitude: lot.longitude),
      startIsKnown: latitude != null,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _latitude = double.parse(picked.latitude.toStringAsFixed(6));
      _longitude = double.parse(picked.longitude.toStringAsFixed(6));
      _apiErrors = {..._apiErrors}..remove('location');
    });
  }

  /// The camera (stamped with where and when it was taken) or the gallery
  /// or a file; sent with Save.
  Future<void> _takePhoto() async {
    final photo = await takeFacilityPhoto(
      context,
      ref,
      onProblem: (problem) {
        if (mounted) setState(() => _photoProblem = problem);
      },
    );
    if (photo == null || !mounted) return;
    setState(() {
      _photo = photo;
      _photoProblem = null;
      _removePhoto = false;
      _failure = null;
      _apiErrors = {..._apiErrors}..remove('photo');
    });
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    setState(() {
      _checked = true;
      _apiErrors = const {};
      _failure = null;
    });
    if (_errors(l10n).isNotEmpty) return;

    final notifier = ref.read(
      facilityGatesProvider(widget.facility.lot.id).notifier,
    );
    setState(() => _saving = true);
    try {
      final gate = widget.gate;
      if (gate == null) {
        await notifier.add(
          name: _name.text.trim(),
          type: _type!,
          latitude: _latitude!,
          longitude: _longitude!,
          photo: _photo,
        );
      } else {
        await notifier.edit(
          gate,
          name: _name.text.trim(),
          type: _type!,
          latitude: _latitude!,
          longitude: _longitude!,
          photo: _photo,
          removePhoto: _removePhoto,
        );
      }
      if (mounted) context.pop();
    } on ApiException catch (failure) {
      if (!mounted) return;
      final fields = failure.code == ApiErrorCode.validationFailed
          ? failure.fieldErrors
          : const <String, List<String>>{};
      const known = {'name', 'type', 'latitude', 'longitude', 'photo'};
      setState(() {
        _saving = false;
        // A photo refused for where or when it was taken must be taken
        // again; the rest of the form stays.
        if (photoRefusalText(l10n, failure) != null) _photo = null;
        // The API's words name the rule precisely (a pin too far from the
        // facility, too many gates), so they are shown as given.
        _apiErrors = {
          for (final entry in fields.entries)
            if (entry.value.isNotEmpty && known.contains(entry.key))
              (entry.key == 'latitude' || entry.key == 'longitude'
                      ? 'location'
                      : entry.key):
                  entry.value.first,
        };
        final other = [
          for (final entry in fields.entries)
            if (!known.contains(entry.key)) ...entry.value,
        ];
        _failure = fields.isEmpty
            ? failure
            : other.isEmpty
            ? null
            : ApiException(
                code: ApiErrorCode.validationFailed,
                message: other.first,
              );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final errors = _errors(l10n);
    final latitude = _latitude;
    final longitude = _longitude;
    final pinned = latitude != null && longitude != null;
    final failure = _failure;
    final existingPhoto = _removePhoto ? null : widget.gate?.photoUrl;
    final photo = _photo;

    Widget errorLine(String? message) => message == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: AppSpace.xs),
            child: Text(
              message,
              style: text.bodySmall.copyWith(color: colors.danger.solid),
            ),
          );

    return AppScaffold(
      title: widget.title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          AppTextField(
            label: l10n.gateName,
            hintText: l10n.gateNameHint,
            controller: _name,
            enabled: !_saving,
            errorText: errors['name'],
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxName)],
            onChanged: (_) =>
                setState(() => _apiErrors = {..._apiErrors}..remove('name')),
          ),
          SectionHeader(l10n.gateTypeTitle),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              for (final type in GateType.choosable)
                AppFilterChip(
                  label: gateTypeText(l10n, type),
                  isSelected: _type == type,
                  onPressed: _saving
                      ? null
                      : () => setState(() {
                          _type = type;
                          _apiErrors = {..._apiErrors}..remove('type');
                        }),
                ),
            ],
          ),
          errorLine(errors['type']),
          SectionHeader(l10n.gateLocationTitle),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  pinned
                      ? l10n.facilityLocationPinned(
                          '${latitude.toStringAsFixed(5)}, '
                          '${longitude.toStringAsFixed(5)}',
                        )
                      : l10n.gateLocationNone,
                  style: text.body,
                ),
                const Gap.xs(),
                Text(
                  l10n.gateLocationHint,
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
                errorLine(errors['location']),
                const Gap.md(),
                SecondaryButton(
                  label: pinned ? l10n.facilityLocationRepin : l10n.gatePin,
                  onPressed: _saving ? null : _pin,
                ),
              ],
            ),
          ),
          SectionHeader(l10n.gatePhotoTitle),
          Text(
            l10n.gatePhotoHint,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          const Gap.sm(),
          if (existingPhoto != null && photo == null) ...[
            Row(
              children: [
                PhotoThumb(
                  url: existingPhoto,
                  label: l10n.gatePhotoOf(_name.text),
                ),
                const Gap.md(),
                TextAction(
                  label: l10n.photoRemove,
                  onPressed: _saving
                      ? null
                      : () => setState(() => _removePhoto = true),
                ),
              ],
            ),
            const Gap.sm(),
          ],
          if (photo != null) ...[
            Row(
              children: [
                ClipRRect(
                  borderRadius: AppRadius.smallAll,
                  child: Image.memory(
                    photo.file.bytes,
                    width: AppSize.photoThumbWidth,
                    height: AppSize.photoThumbHeight,
                    fit: BoxFit.cover,
                    semanticLabel: l10n.gatePhotoOf(_name.text),
                    errorBuilder: (context, _, _) => SizedBox(
                      width: AppSize.photoThumbWidth,
                      height: AppSize.photoThumbHeight,
                      child: ColoredBox(color: colors.surfaceSubtle),
                    ),
                  ),
                ),
                const Gap.md(),
                Expanded(
                  child: Text(
                    photo.takenOnSite ? l10n.photoTakenHere : l10n.photoChosen,
                    style: text.body,
                  ),
                ),
              ],
            ),
            const Gap.sm(),
          ],
          if (_photoProblem case final problem?)
            CaptureProblemBanner(problem: problem),
          errorLine(errors['photo']),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: existingPhoto != null || photo != null
                  ? l10n.gatePhotoReplace
                  : l10n.photoAdd,
              onPressed: _saving ? null : _takePhoto,
            ),
          ),
          if (failure != null) ...[
            const Gap.md(),
            SubmitErrorBanner(
              message:
                  failure.code == ApiErrorCode.validationFailed &&
                      failure.message != null
                  ? failure.message!
                  : gateFailureText(l10n, failure),
            ),
          ],
          const Gap.xl(),
        ],
      ),
      bottom: PrimaryButton(
        label: l10n.gateSave,
        isLoading: _saving,
        onPressed: _saving ? null : _save,
      ),
    );
  }
}
