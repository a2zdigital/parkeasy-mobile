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
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:app/features/vehicles/state/add_vehicle_notifier.dart';
import 'package:app/features/vehicles/ui/my_vehicles_screen.dart';
import 'package:app/features/vehicles/ui/vehicle_trust.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Adding a vehicle: type the number, the API checks it with the RTO, the
/// vehicle is shown as the RC describes it. Closes with the saved vehicle,
/// so a screen that opened it can choose it.
class AddVehicleScreen extends ConsumerStatefulWidget {
  const AddVehicleScreen({super.key});

  @override
  ConsumerState<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends ConsumerState<AddVehicleScreen> {
  final _number = TextEditingController();
  final _nickname = TextEditingController();
  bool _empty = false;

  @override
  void dispose() {
    _number.dispose();
    _nickname.dispose();
    super.dispose();
  }

  static String _failureText(AppLocalizations l10n, ApiException failure) =>
      switch (failure.code) {
        ApiErrorCode.validationFailed => l10n.errVehicleNumberInvalid,
        ApiErrorCode.vehicleLinkRemoved => l10n.errVehicleLinkRemoved,
        _ => l10n.describe(failure),
      };

  Future<void> _confirm(String id, String number) async {
    final answered = await showVehicleConfirmSheet(
      context,
      vehicleId: id,
      registrationNumber: number,
    );
    if (answered && mounted) {
      await ref.read(addVehicleProvider.notifier).refreshSaved();
    }
  }

  void _submit() {
    if (_number.text.trim().isEmpty) {
      setState(() => _empty = true);
      return;
    }
    setState(() => _empty = false);
    ref
        .read(addVehicleProvider.notifier)
        .submit(_number.text, nickname: _nickname.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final state = ref.watch(addVehicleProvider);
    final notifier = ref.read(addVehicleProvider.notifier);
    final failure = state.failure;
    final saved = state.saved;
    // A vehicle the API needs more about asks "Is this your vehicle?" as
    // soon as it is saved.
    ref.listen(addVehicleProvider, (previous, next) {
      final added = next.saved;
      if (added != null &&
          previous?.saved == null &&
          added.relationshipRequired) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _confirm(added.id, added.registrationNumber);
        });
      }
    });

    final Widget body;
    final Widget? bottom;
    if (saved != null) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          AppBanner(
            tone: StatusTone.success,
            // Matched with a recent RTO answer: the owner straight away.
            message: saved.isConfirmedOwner
                ? l10n.addVehicleSavedOwner
                : l10n.addVehicleSaved,
          ),
          const Gap.md(),
          VehicleCard(
            vehicle: saved,
            onConfirm: () => _confirm(saved.id, saved.registrationNumber),
          ),
        ],
      );
      bottom = PrimaryButton(
        label: l10n.addVehicleDone,
        onPressed: () => context.pop(saved),
      );
    } else if (state.needsSize) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          Semantics(
            header: true,
            child: Text(l10n.addVehicleSizeTitle, style: text.h2),
          ),
          const Gap.xs(),
          Text(
            l10n.addVehicleSizeBody,
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          const Gap.lg(),
          for (final size in state.sizeChoices) ...[
            AppCard(
              onTap: state.isChecking ? null : () => notifier.chooseSize(size),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(vehicleSizeName(l10n, size), style: text.h3),
                  if (_sizeHint(l10n, size) case final hint?)
                    Text(
                      hint,
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const Gap.sm(),
          ],
          if (state.isChecking) ...[
            const Gap.sm(),
            Text(l10n.addVehicleChecking, style: text.bodySmall),
          ],
          if (failure != null) ...[
            const Gap.sm(),
            AppBanner(
              tone: StatusTone.danger,
              message: _failureText(l10n, failure),
            ),
          ],
          const Gap.md(),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: l10n.addVehicleOtherNumber,
              onPressed: state.isChecking ? null : notifier.startOver,
            ),
          ),
        ],
      );
      bottom = null;
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          Text(
            l10n.addVehicleIntro,
            style: text.body.copyWith(color: colors.textSecondary),
          ),
          const Gap.lg(),
          AppTextField(
            label: l10n.addVehicleNumberLabel,
            hintText: l10n.addVehicleNumberHint,
            controller: _number,
            enabled: !state.isChecking,
            autofocus: true,
            errorText: _empty ? l10n.addVehicleNumberEmpty : null,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(16),
            ],
          ),
          const Gap.md(),
          AppTextField(
            label: l10n.vehicleNicknameLabel,
            hintText: l10n.vehicleNicknameHint,
            controller: _nickname,
            enabled: !state.isChecking,
            textInputAction: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(50)],
            onSubmitted: (_) => _submit(),
          ),
          if (state.isChecking) ...[
            const Gap.sm(),
            Text(l10n.addVehicleChecking, style: text.bodySmall),
          ],
          if (failure != null) ...[
            const Gap.sm(),
            AppBanner(
              tone: StatusTone.danger,
              message: _failureText(l10n, failure),
            ),
            if (failure.code == ApiErrorCode.providerCheckInProgress)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextAction(
                  label: l10n.actionTryAgain,
                  onPressed: state.isChecking ? null : _submit,
                ),
              ),
          ],
        ],
      );
      bottom = PrimaryButton(
        label: l10n.addVehicleCheck,
        isLoading: state.isChecking,
        onPressed: state.isChecking ? null : _submit,
      );
    }

    return AppScaffold(title: l10n.addVehicleTitle, body: body, bottom: bottom);
  }

  static String? _sizeHint(AppLocalizations l10n, VehicleSize size) =>
      switch (size) {
        VehicleSize.compact => l10n.vehicleSizeCompactHint,
        VehicleSize.sedan => l10n.vehicleSizeSedanHint,
        VehicleSize.suv => l10n.vehicleSizeSuvHint,
        VehicleSize.large => l10n.vehicleSizeLargeHint,
        _ => null,
      };
}
