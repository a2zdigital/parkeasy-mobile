import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/scanning/qr_scanner.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_segmented_control.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/ui/check_out_confirm_sheet.dart';
import 'package:app/features/gate/ui/choose_booking_sheet.dart';
import 'package:app/features/owner/data/owner_repository.dart';
import 'package:app/features/owner/state/owner_booking_notifier.dart';
import 'package:app/features/owner/state/owner_lists.dart';
import 'package:app/features/owner/ui/owner_common.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Gate check-in: the owner types the code from the customer's booking, or
/// scans the QR code that holds the same text, or uses the vehicle's
/// number; and lands on that booking, checked in.
class OwnerCheckInScreen extends ConsumerStatefulWidget {
  const OwnerCheckInScreen({this.bookingId, this.checkOut = false, super.key});

  /// Opens in check-out mode (for a parked booking).
  final bool checkOut;

  /// The booking this was opened from. Checking that booking in returns
  /// to it; another booking's code opens that booking instead.
  final String? bookingId;

  @override
  ConsumerState<OwnerCheckInScreen> createState() => _OwnerCheckInScreenState();
}

class _OwnerCheckInScreenState extends ConsumerState<OwnerCheckInScreen> {
  final _code = TextEditingController();
  final _number = TextEditingController();

  /// At check-in by code: the plate, optional, checked against the
  /// booking's vehicle.
  final _plate = TextEditingController();
  bool _byVehicle = false;
  bool _plateRead = false;
  bool _busy = false;
  late bool _checkingOut = widget.checkOut;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    _number.dispose();
    _plate.dispose();
    super.dispose();
  }

  /// Fills in the number read from the plate, for the owner to check.
  Future<void> _scanPlate(PlateReader reader) async {
    if (_busy) return;
    final candidates = await reader.read(context);
    if (candidates == null || !mounted) return;
    setState(() {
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
    // A signed pass is sent exactly as scanned; it is never shown or edited.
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
    });
    try {
      final repository = ref.read(ownerRepositoryProvider);
      final Booking booking;
      if (_checkingOut) {
        // Verify first and show the booking; nothing changes until confirmed.
        final found = await sendChoosingBooking(
          context,
          credential,
          repository.verifyCheckOut,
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
        booking = await repository.checkOutAtGate(found.$2, choice);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.checkOutDone(booking.reference))),
          );
        }
      } else {
        final done = await sendChoosingBooking(
          context,
          credential,
          repository.checkInAtGate,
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
      ref.invalidate(ownerBookingsProvider);
      final from = widget.bookingId;
      if (from != null) ref.invalidate(ownerBookingProvider(from));
      if (!mounted) return;
      if (booking.id == from) {
        context.pop();
      } else {
        context.pushReplacement(Routes.ownerBooking(booking.id));
      }
    } on ApiException catch (failure) {
      if (!mounted) return;
      final out = _checkingOut;
      setState(() {
        _busy = false;
        _error = switch (failure.code) {
          ApiErrorCode.validationFailed when credential.vehicleNumber != null =>
            l10n.errVehicleNumberInvalid,
          ApiErrorCode.vehiclePlateMismatch => l10n.errVehiclePlateMismatch,
          ApiErrorCode.checkInCodeNotFound => l10n.errCheckInCodeNotFound,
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
          ApiErrorCode.checkInNotAllowed || ApiErrorCode.invalidBookingState
              when _checkingOut =>
            l10n.errCheckOutNotAllowed,
          ApiErrorCode.checkInNotAllowed => checkInRefusalText(l10n, failure),
          ApiErrorCode.bookingExpired => l10n.bannerNoShow,
          ApiErrorCode.invalidBookingState => l10n.errCheckInBookingState,
          _ => ownerAccessText(l10n, failure) ?? l10n.describe(failure),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _error;
    final plateReader = ref.watch(plateReaderProvider);

    return AppScaffold(
      title: l10n.ownerCheckInTitle,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          AppSegmentedControl<bool>(
            segments: [(false, l10n.gateCheckIn), (true, l10n.gateCheckOut)],
            selected: _checkingOut,
            onChanged: (out) => setState(() {
              _checkingOut = out;
              _error = null;
            }),
          ),
          const Gap.md(),
          AppSegmentedControl<bool>(
            segments: [(false, l10n.gateByCode), (true, l10n.gateByVehicle)],
            selected: _byVehicle,
            onChanged: (byVehicle) => setState(() {
              _byVehicle = byVehicle;
              _plateRead = false;
              _error = null;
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
              label: _checkingOut
                  ? l10n.ownerCheckOutCodeLabel
                  : l10n.ownerCheckInCodeLabel,
              hintText: l10n.ownerCheckInCodeHint,
              helperText: _checkingOut
                  ? l10n.ownerCheckOutHelp
                  : l10n.ownerCheckInHelp,
              controller: _code,
              enabled: !_busy,
              autofocus: true,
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
        ],
      ),
      bottom: PrimaryButton(
        label: _checkingOut ? l10n.gateCheckOut : l10n.ownerCheckInSubmit,
        isLoading: _busy,
        onPressed: _submit,
      ),
    );
  }
}
