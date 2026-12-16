import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/scanning/qr_scanner.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_filter_chip.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_segmented_control.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/ui/check_out_confirm_sheet.dart';
import 'package:app/features/gate/ui/choose_booking_sheet.dart';
import 'package:app/features/gate/ui/walk_in_panel.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The gate, for an attendant: check a vehicle in or out by scanning the
/// customer's QR code, typing their code, or by the vehicle's number. Shows what happened and stays
/// on this screen for the next car.
class GateScreen extends ConsumerStatefulWidget {
  const GateScreen({super.key});

  @override
  ConsumerState<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends ConsumerState<GateScreen> {
  final _code = TextEditingController();
  final _number = TextEditingController();

  /// At check-in by code: the plate, optional, checked against the
  /// booking's vehicle.
  final _plate = TextEditingController();
  bool _checkingOut = false;
  bool _byVehicle = false;
  bool _plateRead = false;
  bool _busy = false;

  /// The facility whose walk-ins are shown, when there are several.
  String? _walkInLot;
  String? _error;
  ({Booking booking, bool out})? _done;

  @override
  void dispose() {
    _code.dispose();
    _number.dispose();
    _plate.dispose();
    super.dispose();
  }

  /// Fills in the number read from the plate, for the person to check.
  Future<void> _scanPlate(PlateReader reader) async {
    if (_busy) return;
    final candidates = await reader.read(context);
    if (candidates == null || !mounted) return;
    setState(() {
      _done = null;
      if (candidates.isEmpty) {
        _plateRead = false;
        _error = context.l10n.gatePlateNotRead;
      } else {
        (_byVehicle ? _number : _plate).text = candidates.first;
        _plateRead = true;
        _error = null;
      }
    });
  }

  Future<void> _scan() async {
    if (_busy) return;
    final scanned = await ref.read(qrScannerProvider).scan(context);
    if (scanned == null || !mounted) return;
    if (isGatePass(scanned)) {
      await _submit(scanned.trim());
      return;
    }
    _code.text = scanned;
    await _submit();
  }

  Future<void> _submit([String? pass]) async {
    if (_busy) return;
    final l10n = context.l10n;
    final GateCredential credential;
    // At check-in, the plate typed or scanned beside the code.
    final plate = PlateNumbers.normalise(_plate.text);
    final confirming = !_checkingOut && plate.isNotEmpty ? plate : null;
    if (pass != null) {
      credential = GateCredential.code(pass, vehicleNumber: confirming);
    } else if (_byVehicle) {
      final number = PlateNumbers.normalise(_number.text);
      if (number.isEmpty) {
        setState(() => _error = l10n.gateVehicleEmpty);
        return;
      }
      credential = GateCredential.vehicle(number);
    } else {
      final code = _code.text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
      if (code.isEmpty) {
        setState(() => _error = l10n.ownerCheckInEmpty);
        return;
      }
      credential = GateCredential.code(code, vehicleNumber: confirming);
    }

    setState(() {
      _busy = true;
      _error = null;
      _done = null;
    });
    final out = _checkingOut;
    try {
      final gate = ref.read(gateRepositoryProvider);
      final Booking booking;
      if (out) {
        // Verify first and show the booking; nothing changes until confirmed.
        final found = await sendChoosingBooking(
          context,
          credential,
          gate.verifyCheckOut,
          onChoosing: (choosing) {
            if (mounted) setState(() => _busy = !choosing);
          },
        );
        if (!mounted) return;
        // No spinner while the person reads and decides.
        setState(() => _busy = false);
        if (found == null) return;
        final choice = await confirmCheckOut(context, found.$1);
        if (choice == null || !mounted) return;
        setState(() => _busy = true);
        booking = await gate.checkOut(found.$2, choice);
      } else {
        final done = await sendChoosingBooking(
          context,
          credential,
          gate.checkIn,
          onChoosing: (choosing) {
            if (mounted) setState(() => _busy = !choosing);
          },
        );
        if (!mounted) return;
        if (done == null) {
          setState(() => _busy = false);
          return;
        }
        booking = done.$1;
      }
      if (!mounted) return;
      _code.clear();
      _number.clear();
      setState(() {
        _busy = false;
        _plateRead = false;
        _done = (booking: booking, out: out);
      });
    } on ApiException catch (failure) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = switch (failure.code) {
          ApiErrorCode.validationFailed when credential.vehicleNumber != null =>
            l10n.errVehicleNumberInvalid,
          ApiErrorCode.vehiclePlateMismatch => l10n.errVehiclePlateMismatch,
          ApiErrorCode.checkInCodeNotFound => l10n.gateCodeNotFound,
          ApiErrorCode.checkOutCodeNotFound => l10n.errCheckOutCodeNotFound,
          ApiErrorCode.gatePassExpired => l10n.errGatePassExpired,
          ApiErrorCode.alreadyCheckedOut => l10n.errAlreadyCheckedOut,
          ApiErrorCode.checkInCodeAtCheckOut => l10n.errCheckInCodeAtCheckOut,
          ApiErrorCode.extraTimeAlreadyCollected => l10n.errAlreadyCheckedOut,
          // The server or the connection failed: nothing was completed,
          // and the person can try again.
          ApiErrorCode.network when out => l10n.errCheckOutFailed,
          ApiErrorCode.timeout when out => l10n.errCheckOutTimeout,
          ApiErrorCode.internalError ||
          ApiErrorCode.serviceUnavailable ||
          ApiErrorCode.unknown when out => l10n.errCheckOutServer,
          ApiErrorCode.bookingPaymentRequired => l10n.errBookingPaymentRequired,
          ApiErrorCode.bookingPaymentAmountMismatch =>
            l10n.errBookingPaymentAmountMismatch,
          ApiErrorCode.extraTimeAmountChanged => l10n.errExtraTimeAmountChanged,
          ApiErrorCode.extraTimePaymentRequired =>
            l10n.errExtraTimePaymentRequired,
          ApiErrorCode.checkOutNotAllowed => l10n.errCheckOutNotAllowed,
          ApiErrorCode.checkInNotAllowed || ApiErrorCode.invalidBookingState =>
            out ? l10n.errCheckOutNotAllowed : l10n.errCheckInNotAllowed,
          _ => l10n.describe(failure),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final facilities = ref.watch(gateFacilitiesProvider);
    final plateReader = ref.watch(plateReaderProvider);
    final error = _error;
    final done = _done;

    final names = facilities.valueOrNull ?? const <GateFacility>[];
    if (facilities.hasValue && names.isEmpty) {
      return AppScaffold(
        title: l10n.gateTitle,
        body: EmptyState(
          icon: Icons.lock_outline,
          title: l10n.gateNoFacilitiesTitle,
          body: l10n.gateNoFacilitiesBody,
        ),
      );
    }

    // The facility whose walk-ins are shown: the one chosen, else the first.
    final walkInLot = names.any((f) => f.id == _walkInLot)
        ? _walkInLot
        : names.firstOrNull?.id;

    return AppScaffold(
      title: l10n.gateTitle,
      // Always one tap away, whatever is on screen.
      actions: [
        if (walkInLot != null)
          TextButton.icon(
            onPressed: () => parkWalkIn(context, walkInLot),
            icon: const Icon(Icons.add),
            label: Text(l10n.gateWalkInAction),
          ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          if (names.isNotEmpty)
            Text(
              l10n.gateAt(names.map((f) => f.name).join(', ')),
              style: text.bodySmall.copyWith(color: colors.textSecondary),
            ),
          const Gap.md(),
          AppSegmentedControl<bool>(
            segments: [(false, l10n.gateCheckIn), (true, l10n.gateCheckOut)],
            selected: _checkingOut,
            onChanged: (out) => setState(() {
              _checkingOut = out;
              _error = null;
              _done = null;
            }),
          ),
          const Gap.lg(),
          AppSegmentedControl<bool>(
            segments: [(false, l10n.gateByCode), (true, l10n.gateByVehicle)],
            selected: _byVehicle,
            onChanged: (byVehicle) => setState(() {
              _byVehicle = byVehicle;
              _plateRead = false;
              _error = null;
              _done = null;
            }),
          ),
          const Gap.md(),
          if (_byVehicle) ...[
            if (plateReader != null) ...[
              SecondaryButton(
                label: l10n.gateScanPlate,
                onPressed: _busy ? null : () => _scanPlate(plateReader),
              ),
              const Gap.md(),
            ],
            AppTextField(
              label: l10n.gateVehicleLabel,
              hintText: l10n.gateVehicleHint,
              helperText: _plateRead
                  ? l10n.gatePlateRead
                  : l10n.gateVehicleHelp,
              controller: _number,
              enabled: !_busy,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
                LengthLimitingTextInputFormatter(16),
              ],
              onChanged: (_) {
                if (_plateRead) setState(() => _plateRead = false);
              },
              onSubmitted: (_) => _submit(),
            ),
          ] else ...[
            SecondaryButton(
              label: l10n.ownerCheckInScan,
              onPressed: _busy ? null : _scan,
            ),
            const Gap.md(),
            AppTextField(
              label: l10n.ownerCheckInCodeLabel,
              hintText: l10n.ownerCheckInCodeHint,
              controller: _code,
              enabled: !_busy,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
                LengthLimitingTextInputFormatter(12),
              ],
              onSubmitted: (_) => _submit(),
            ),
            if (!_checkingOut) ...[
              const Gap.md(),
              AppTextField(
                label: l10n.gateConfirmPlateLabel,
                hintText: l10n.gateVehicleHint,
                helperText: _plateRead
                    ? l10n.gatePlateRead
                    : l10n.gateConfirmPlateHelp,
                controller: _plate,
                enabled: !_busy,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
                  LengthLimitingTextInputFormatter(16),
                ],
                onChanged: (_) {
                  if (_plateRead) setState(() => _plateRead = false);
                },
                onSubmitted: (_) => _submit(),
              ),
              if (plateReader != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextAction(
                    label: l10n.gateScanPlate,
                    onPressed: _busy ? null : () => _scanPlate(plateReader),
                  ),
                ),
            ],
          ],
          if (error != null) ...[
            const Gap.sm(),
            AppBanner(tone: StatusTone.danger, message: error),
          ],
          if (done != null) ...[
            const Gap.sm(),
            AppBanner(
              tone: StatusTone.success,
              message: done.out
                  ? l10n.gateCheckedOut(done.booking.reference)
                  : done.booking.spaceLabel == null
                  ? l10n.gateCheckedIn(done.booking.reference)
                  : l10n.gateCheckedInBay(
                      done.booking.reference,
                      done.booking.spaceLabel!,
                    ),
            ),
          ],
          if (names.isNotEmpty) ...[
            SectionHeader(l10n.gateWalkInsTitle),
            if (names.length > 1) ...[
              Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                children: [
                  for (final facility in names)
                    AppFilterChip(
                      label: facility.name,
                      isSelected: walkInLot == facility.id,
                      onPressed: () => setState(() => _walkInLot = facility.id),
                    ),
                ],
              ),
              const Gap.md(),
            ],
            WalkInPanel(lotId: walkInLot!),
            const Gap.lg(),
          ],
        ],
      ),
      bottom: PrimaryButton(
        label: _checkingOut ? l10n.gateCheckOut : l10n.gateCheckIn,
        isLoading: _busy,
        onPressed: _submit,
      ),
    );
  }
}
