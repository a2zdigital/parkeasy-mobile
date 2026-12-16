import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_filter_chip.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/submit_error_banner.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/state/walk_in_notifiers.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Parks a vehicle that came without the app. Returns the booking made,
/// or null when the person backed out.
Future<Booking?> showParkWalkInSheet(BuildContext context, String lotId) =>
    showModalBottomSheet<Booking>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ParkWalkInSheet(lotId: lotId),
    );

/// The plate (typed or read from the plate with the camera), the vehicle
/// type from the facility's own, and an optional note.
class ParkWalkInSheet extends ConsumerStatefulWidget {
  const ParkWalkInSheet({required this.lotId, super.key});

  final String lotId;

  @override
  ConsumerState<ParkWalkInSheet> createState() => _ParkWalkInSheetState();
}

class _ParkWalkInSheetState extends ConsumerState<ParkWalkInSheet> {
  static const _maxNote = 200;

  final _plate = TextEditingController();
  final _note = TextEditingController();
  String? _type;
  bool _checked = false;
  bool _plateRead = false;
  String? _scanNote;

  @override
  void dispose() {
    _plate.dispose();
    _note.dispose();
    super.dispose();
  }

  String get _number => PlateNumbers.normalise(_plate.text);

  Future<void> _scan(PlateReader reader) async {
    final candidates = await reader.read(context);
    if (candidates == null || !mounted) return;
    setState(() {
      if (candidates.isEmpty) {
        _plateRead = false;
        _scanNote = context.l10n.gatePlateNotRead;
      } else {
        _plate.text = candidates.first;
        _plateRead = true;
        _scanNote = null;
      }
    });
  }

  Future<void> _park(String? type) async {
    setState(() => _checked = true);
    if (_number.isEmpty || type == null) return;
    await ref
        .read(parkWalkInProvider(widget.lotId).notifier)
        .park(vehicleNumber: _number, vehicleType: type, note: _note.text);
  }

  static String _failureText(AppLocalizations l10n, ApiException failure) =>
      switch (failure.code) {
        ApiErrorCode.slotUnavailable => l10n.walkInFull,
        ApiErrorCode.vehicleAlreadyBooked => l10n.walkInAlreadyBooked,
        ApiErrorCode.vehicleTypeNotSupported => l10n.errVehicleNotSupported,
        ApiErrorCode.parkingLotNotBookable => l10n.walkInNotBookable,
        ApiErrorCode.validationFailed => l10n.errVehicleNumberInvalid,
        _ => l10n.describe(failure),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final provider = parkWalkInProvider(widget.lotId);
    final state = ref.watch(provider);
    final occupancy = ref.watch(occupancyProvider(widget.lotId));
    final pools = occupancy.valueOrNull?.pools ?? const [];
    final reader = ref.watch(plateReaderProvider);
    final busy = state.isSubmitting;
    final failure = state.failure;
    // One vehicle type needs no choosing.
    final type =
        _type ?? (pools.length == 1 ? pools.single.vehicleType.code : null);

    ref.listen(provider, (previous, next) {
      final parked = next.parked;
      if (parked != null && previous?.parked == null) {
        Navigator.of(context).pop(parked);
      }
    });

    final fieldErrors = failure?.code == ApiErrorCode.validationFailed
        ? failure!.fieldErrors
        : const <String, List<String>>{};
    final plateError = _checked && _number.isEmpty
        ? l10n.gateVehicleEmpty
        : fieldErrors['vehicle_number']?.firstOrNull;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpace.lg,
        0,
        AppSpace.lg,
        AppSpace.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.walkInParkTitle, style: text.h2),
          const Gap.xs(),
          Text(
            l10n.walkInParkIntro,
            style: text.bodySmall.copyWith(color: colors.textSecondary),
          ),
          const Gap.lg(),
          AppTextField(
            label: l10n.gateVehicleLabel,
            hintText: l10n.gateVehicleHint,
            helperText: _plateRead ? l10n.gatePlateRead : null,
            controller: _plate,
            enabled: !busy,
            errorText: plateError,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
              LengthLimitingTextInputFormatter(16),
            ],
            onChanged: (_) => setState(() => _plateRead = false),
          ),
          if (reader != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextAction(
                label: l10n.gateScanPlate,
                onPressed: busy ? null : () => _scan(reader),
              ),
            ),
          if (_scanNote case final note?) ...[
            AppBanner(tone: StatusTone.warning, message: note),
            const Gap.sm(),
          ],
          SectionHeader(l10n.walkInVehicleType),
          if (occupancy.isLoading && pools.isEmpty)
            const Skeleton(height: AppSize.touchTarget)
          else if (pools.isEmpty)
            Text(
              l10n.walkInNoVehicleTypes,
              style: text.body.copyWith(color: colors.textSecondary),
            )
          else
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                for (final pool in pools)
                  AppFilterChip(
                    label: l10n.walkInTypeChoice(
                      pool.vehicleType.name,
                      pool.counts.freeNow,
                    ),
                    isSelected: type == pool.vehicleType.code,
                    onPressed: busy
                        ? null
                        : () => setState(() => _type = pool.vehicleType.code),
                  ),
              ],
            ),
          if (_checked && type == null && pools.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: Text(
                l10n.walkInChooseType,
                style: text.bodySmall.copyWith(color: colors.danger.strong),
              ),
            ),
          const Gap.lg(),
          AppTextField(
            label: l10n.walkInNoteLabel,
            hintText: l10n.walkInNoteHint,
            controller: _note,
            enabled: !busy,
            textInputAction: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxNote)],
          ),
          if (failure != null) ...[
            const Gap.md(),
            SubmitErrorBanner(message: _failureText(l10n, failure)),
          ],
          const Gap.lg(),
          PrimaryButton(
            label: l10n.walkInParkAction,
            isLoading: busy,
            onPressed: busy || pools.isEmpty ? null : () => _park(type),
          ),
        ],
      ),
    );
  }
}
