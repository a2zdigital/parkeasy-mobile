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
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/state/vehicle_trust_notifier.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

String relationshipName(AppLocalizations l10n, VehicleRelationship r) =>
    switch (r) {
      VehicleRelationship.family => l10n.vehicleRelationshipFamily,
      VehicleRelationship.driver => l10n.vehicleRelationshipDriver,
      VehicleRelationship.company => l10n.vehicleRelationshipCompany,
      VehicleRelationship.rented => l10n.vehicleRelationshipRented,
      VehicleRelationship.owner => l10n.vehicleBadgeOwner,
      VehicleRelationship.unknown => '',
    };

String? _relationshipHint(AppLocalizations l10n, VehicleRelationship r) =>
    switch (r) {
      VehicleRelationship.family => l10n.vehicleRelationshipFamilyHint,
      VehicleRelationship.driver => l10n.vehicleRelationshipDriverHint,
      VehicleRelationship.company => l10n.vehicleRelationshipCompanyHint,
      VehicleRelationship.rented => l10n.vehicleRelationshipRentedHint,
      _ => null,
    };

/// What we know about a vehicle's standing, as chips: blocked, paused
/// for review, RC not verified, owner, or verified with how it is used.
class VehicleBadges extends StatelessWidget {
  const VehicleBadges({required this.vehicle, super.key});

  final Vehicle vehicle;

  static List<(StatusTone, IconData, String)> badgesFor(
    AppLocalizations l10n,
    Vehicle vehicle,
  ) {
    final relationship = vehicle.relationship;
    return [
      if (vehicle.blocked)
        (StatusTone.danger, Icons.block, l10n.vehicleBadgeBlocked),
      if (vehicle.isSuspended)
        (
          StatusTone.warning,
          Icons.pause_circle_outline,
          l10n.vehicleBadgeSuspended,
        ),
      if (!vehicle.rcVerified)
        (
          StatusTone.warning,
          Icons.error_outline,
          l10n.vehicleBadgeRcNotVerified,
        ),
      if (vehicle.rcVerified && vehicle.isConfirmedOwner)
        (StatusTone.success, Icons.verified_outlined, l10n.vehicleBadgeOwner)
      else if (vehicle.rcVerified &&
          relationship != null &&
          VehicleRelationship.chosen.contains(relationship))
        (
          StatusTone.success,
          Icons.verified_outlined,
          l10n.vehicleBadgeVerified(relationshipName(l10n, relationship)),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final badges = badgesFor(context.l10n, vehicle);
    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        for (final (tone, icon, label) in badges)
          StatusChip(tone: tone, icon: icon, label: label),
      ],
    );
  }
}

/// Opens "Is this your vehicle?" as a sheet. True once answered.
Future<bool> showVehicleConfirmSheet(
  BuildContext context, {
  required String vehicleId,
  required String registrationNumber,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSize.screenPadding,
            0,
            AppSize.screenPadding,
            AppSpace.xl,
          ),
          child: VehicleConfirmPanel(
            vehicleId: vehicleId,
            registrationNumber: registrationNumber,
            onDone: () => Navigator.of(context).pop(true),
            onLater: () => Navigator.of(context).pop(false),
          ),
        ),
      ),
    ) ??
    false;

/// The same question as a page, opened from booking with only the
/// vehicle's id. Closes with true once answered.
class VehicleConfirmScreen extends ConsumerWidget {
  const VehicleConfirmScreen({required this.vehicleId, super.key});

  final String vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final vehicle = ref.watch(vehicleProvider(vehicleId));
    return AppScaffold(
      title: l10n.vehicleConfirmTitle,
      body: switch (vehicle) {
        AsyncData(:final value) => Padding(
          padding: const EdgeInsets.only(top: AppSpace.md),
          child: VehicleConfirmPanel(
            vehicleId: vehicleId,
            registrationNumber: value.registrationNumber,
            showTitle: false,
            onDone: () => context.pop(true),
            onLater: () => context.pop(false),
          ),
        ),
        AsyncError(:final error) => ErrorState(
          failure: error is ApiException
              ? error
              : const ApiException(code: ApiErrorCode.unknown),
          onRetry: () => ref.invalidate(vehicleProvider(vehicleId)),
        ),
        _ => const SkeletonCard(),
      },
    );
  }
}

/// "Is this your vehicle?" — "Yes, it's mine" checks the RC owner's name;
/// "No" asks how the vehicle is used. Both book exactly the same.
class VehicleConfirmPanel extends ConsumerWidget {
  const VehicleConfirmPanel({
    required this.vehicleId,
    required this.registrationNumber,
    required this.onDone,
    required this.onLater,
    this.showTitle = true,
    super.key,
  });

  final String vehicleId;
  final String registrationNumber;
  final VoidCallback onDone;
  final VoidCallback onLater;
  final bool showTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final provider = vehicleConfirmProvider(vehicleId);
    final state = ref.watch(provider);
    final notifier = ref.read(provider.notifier);
    final failure = state.failure;
    final session = ref.watch(sessionControllerProvider);
    final profileName = session is SignedIn ? session.user.name?.trim() : null;
    final placeholderName = isPlaceholderName(profileName);

    Future<void> updateName() async {
      await context.push<void>(Routes.vehiclesProfileName);
      notifier.startOver();
    }

    final updateNameAction = TextAction(
      label: l10n.vehicleUpdateName,
      onPressed: state.isBusy ? null : updateName,
    );

    final children = <Widget>[];
    switch (state.step) {
      case ConfirmStep.ask:
        children.addAll([
          Text(
            l10n.vehicleConfirmBody(registrationNumber),
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          const Gap.sm(),
          if (placeholderName) ...[
            AppBanner(
              tone: StatusTone.warning,
              message: l10n.vehicleConfirmNamePlaceholder,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: updateNameAction,
            ),
          ] else
            Text(
              l10n.vehicleConfirmComparesName(profileName ?? ''),
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          const Gap.lg(),
          _Choice(
            title: l10n.vehicleConfirmMine,
            hint: l10n.vehicleConfirmMineHint,
            onTap: state.isBusy ? null : notifier.checkOwner,
          ),
          const Gap.sm(),
          _Choice(
            title: l10n.vehicleConfirmNotMine,
            hint: l10n.vehicleConfirmNotMineHint,
            onTap: state.isBusy ? null : notifier.notMine,
          ),
          if (state.isBusy) ...[
            const Gap.md(),
            Row(
              children: [
                const SizedBox.square(
                  dimension: AppSize.spinnerSmall,
                  child: CircularProgressIndicator(
                    strokeWidth: AppSize.focusBorderWidth,
                  ),
                ),
                const Gap.sm(),
                Text(l10n.vehicleConfirmChecking, style: text.bodySmall),
              ],
            ),
          ],
        ]);
      case ConfirmStep.notMatched:
        final comparedWith = state.ownerCheck?.comparedWith;
        children.addAll([
          AppBanner(
            tone: StatusTone.info,
            message: state.alreadyChecked
                ? l10n.errVehicleOwnerAlreadyChecked
                : comparedWith != null && comparedWith.isNotEmpty
                ? l10n.vehicleOwnerNotMatchedName(comparedWith)
                : l10n.vehicleOwnerNotMatched,
          ),
          const Gap.lg(),
          PrimaryButton(
            label: l10n.vehicleTellUsHow,
            onPressed: notifier.notMine,
          ),
          const Gap.sm(),
          SecondaryButton(label: l10n.vehicleUpdateName, onPressed: updateName),
        ]);
      case ConfirmStep.relationship:
        children.addAll([
          Semantics(
            header: true,
            child: Text(l10n.vehicleRelationshipTitle, style: text.h3),
          ),
          const Gap.md(),
          for (final relationship in VehicleRelationship.chosen) ...[
            _Choice(
              title: relationshipName(l10n, relationship),
              hint: _relationshipHint(l10n, relationship),
              onTap: state.isBusy ? null : () => notifier.choose(relationship),
            ),
            const Gap.sm(),
          ],
          if (state.isBusy) const LinearProgressIndicator(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: l10n.actionBack,
              onPressed: state.isBusy ? null : notifier.back,
            ),
          ),
        ]);
      case ConfirmStep.done:
        children.addAll([
          AppBanner(
            tone: StatusTone.success,
            message: state.outcome == ConfirmOutcome.owner
                ? l10n.vehicleOwnerMatched
                : l10n.vehicleRelationshipSaved,
          ),
          const Gap.lg(),
          PrimaryButton(label: l10n.addVehicleDone, onPressed: onDone),
        ]);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle) ...[
          Semantics(
            header: true,
            child: Text(l10n.vehicleConfirmTitle, style: text.h2),
          ),
          const Gap.sm(),
        ],
        ...children,
        if (failure != null) ...[
          const Gap.md(),
          AppBanner(tone: StatusTone.danger, message: l10n.describe(failure)),
          if (failure.code == ApiErrorCode.providerCheckInProgress &&
              state.step == ConfirmStep.ask)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.actionTryAgain,
                onPressed: state.isBusy ? null : notifier.checkOwner,
              ),
            ),
        ],
        if (state.step != ConfirmStep.done) ...[
          const Gap.sm(),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextAction(
              label: l10n.vehicleConfirmLater,
              onPressed: state.isBusy ? null : onLater,
            ),
          ),
        ],
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.title, required this.onTap, this.hint});

  final String title;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.text;
    final colors = context.colors;
    return Semantics(
      button: true,
      child: AppCard(
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.h3),
                  if (hint case final hint?)
                    Text(
                      hint,
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: colors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// "Someone else added my vehicle", with an optional note. Shows the
/// outcome in a snack bar.
Future<void> showMisuseReportSheet(
  BuildContext context, {
  required Vehicle vehicle,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (context) => _MisuseSheet(vehicle: vehicle),
);

class _MisuseSheet extends ConsumerStatefulWidget {
  const _MisuseSheet({required this.vehicle});

  final Vehicle vehicle;

  @override
  ConsumerState<_MisuseSheet> createState() => _MisuseSheetState();
}

class _MisuseSheetState extends ConsumerState<_MisuseSheet> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final provider = misuseReportProvider(widget.vehicle.id);
    final state = ref.watch(provider);
    final failure = state.failure;
    final sent = state.sent;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSize.screenPadding,
          0,
          AppSize.screenPadding,
          AppSpace.xl + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.vehicleMisuseTitle(widget.vehicle.registrationNumber),
                style: text.h2,
              ),
            ),
            const Gap.sm(),
            if (sent != null) ...[
              AppBanner(
                tone: StatusTone.success,
                message: l10n.vehicleMisuseSent(sent.suspendedLinks),
              ),
              const Gap.lg(),
              PrimaryButton(
                label: l10n.addVehicleDone,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ] else ...[
              Text(
                l10n.vehicleMisuseBody,
                style: text.body.copyWith(color: colors.textSecondary),
              ),
              const Gap.md(),
              AppTextField(
                label: l10n.vehicleMisuseNoteLabel,
                hintText: l10n.vehicleMisuseNoteHint,
                controller: _note,
                enabled: !state.isSending,
                inputFormatters: [LengthLimitingTextInputFormatter(500)],
              ),
              if (failure != null) ...[
                const Gap.sm(),
                AppBanner(
                  tone: StatusTone.danger,
                  message: l10n.describe(failure),
                ),
              ],
              const Gap.md(),
              PrimaryButton(
                label: l10n.vehicleMisuseSend,
                isLoading: state.isSending,
                onPressed: () =>
                    ref.read(provider.notifier).send(note: _note.text),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
