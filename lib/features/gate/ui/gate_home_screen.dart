import 'dart:async';

import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/money/money.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/scanning/qr_scanner.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_segmented_control.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/data/guard_session.dart';
import 'package:app/features/gate/state/gate_desk.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/features/gate/state/walk_in_notifiers.dart';
import 'package:app/features/gate/ui/check_out_confirm_sheet.dart';
import 'package:app/features/gate/ui/choose_booking_sheet.dart';
import 'package:app/features/gate/ui/gate_error_text.dart';
import 'package:app/features/gate/ui/gate_facility_chip.dart';
import 'package:app/features/gate/ui/walk_in_panel.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Where the gate is in handling one car.
enum _Phase { ready, finding, found, acting, done, failed }

/// The home tab of gate mode, laid out for the guard at the gate: how many
/// spaces are free, then one big button for each thing that happens there
/// (scan the customer's QR code, scan the number plate, park a car that
/// has no booking) and typing as the fallback. A scan finds the booking,
/// and one action checks it in or out. After a success it is ready for the next car on its
/// own within [AppMotion.gateReady], or at once with "Next car".
class GateHomeScreen extends ConsumerStatefulWidget {
  const GateHomeScreen({super.key});

  @override
  ConsumerState<GateHomeScreen> createState() => _GateHomeScreenState();
}

class _GateHomeScreenState extends ConsumerState<GateHomeScreen> {
  _Phase _phase = _Phase.ready;
  Booking? _booking;
  GateCredential? _credential;
  bool _out = false;
  String? _error;
  Timer? _readyTimer;

  @override
  void dispose() {
    _readyTimer?.cancel();
    super.dispose();
  }

  bool get _isBusy => _phase == _Phase.finding || _phase == _Phase.acting;

  void _ready() {
    _readyTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _phase = _Phase.ready;
      _booking = null;
      _credential = null;
      _error = null;
    });
  }

  void _fail(
    ApiException failure, {
    required bool out,
    bool byVehicle = false,
  }) {
    if (!mounted) return;
    unawaited(HapticFeedback.heavyImpact());
    setState(() {
      _phase = _Phase.failed;
      _error = gateErrorText(
        context.l10n,
        failure,
        out: out,
        byVehicle: byVehicle,
      );
    });
  }

  Future<void> _scanQr() async {
    if (_isBusy) return;
    final scanned = await ref.read(qrScannerProvider).scan(context);
    if (scanned == null || !mounted) return;
    final text = scanned.trim();
    if (isGatePass(text)) {
      // PE1 checks in, PE2 checks out; sent exactly as scanned.
      await _find(GateCredential.code(text), out: text.startsWith('PE2.'));
    } else {
      await _find(
        GateCredential.code(
          text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase(),
        ),
      );
    }
  }

  Future<void> _scanPlate(PlateReader reader) async {
    if (_isBusy) return;
    final candidates = await reader.read(context);
    if (candidates == null || !mounted) return;
    if (candidates.isEmpty) {
      unawaited(HapticFeedback.heavyImpact());
      setState(() {
        _phase = _Phase.failed;
        _error = context.l10n.gatePlateNotRead;
      });
      return;
    }
    await _find(GateCredential.vehicle(candidates.first));
  }

  Future<void> _enter() async {
    if (_isBusy) return;
    final credential = await showModalBottomSheet<GateCredential>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _EnterSheet(),
    );
    if (credential != null) await _find(credential);
  }

  /// Finds the booking for [credential]. With [out] unknown (a typed code or
  /// a plate), a booking to check in is looked for first, then a parked one
  /// to check out.
  Future<void> _find(GateCredential credential, {bool? out}) async {
    _readyTimer?.cancel();
    final desk = ref.read(gateDeskProvider);
    setState(() {
      _phase = _Phase.finding;
      _error = null;
    });

    void choosing(bool open) {
      if (mounted) {
        setState(() => _phase = open ? _Phase.ready : _Phase.finding);
      }
    }

    var lookingOut = out ?? false;
    try {
      (Booking, GateCredential)? found;
      if (lookingOut) {
        found = await sendChoosingBooking(
          context,
          credential,
          desk.findForCheckOut,
          onChoosing: choosing,
        );
      } else {
        try {
          found = await sendChoosingBooking(
            context,
            credential,
            desk.findForCheckIn,
            onChoosing: choosing,
          );
        } on ApiException catch (first) {
          if (out != null || !_mayBeParked(first) || !mounted) rethrow;
          lookingOut = true;
          try {
            found = await sendChoosingBooking(
              context,
              credential,
              desk.findForCheckOut,
              onChoosing: choosing,
            );
          } on ApiException catch (second) {
            // Neither to check in nor parked: say what checking in found.
            if (_isNotFound(second)) {
              lookingOut = false;
              throw first;
            }
            rethrow;
          }
        }
      }
      if (!mounted) return;
      if (found == null) {
        _ready();
        return;
      }
      unawaited(HapticFeedback.selectionClick());
      setState(() {
        _phase = _Phase.found;
        _booking = found!.$1;
        _credential = found.$2;
        _out = lookingOut;
      });
    } on ApiException catch (failure) {
      _fail(failure, out: lookingOut, byVehicle: credential.isVehicle);
    }
  }

  static bool _isNotFound(ApiException failure) =>
      failure.code == ApiErrorCode.checkInCodeNotFound ||
      failure.code == ApiErrorCode.checkOutCodeNotFound ||
      failure.code == ApiErrorCode.vehicleBookingNotFound;

  /// Not a booking to check in, but perhaps one parked to check out.
  static bool _mayBeParked(ApiException failure) =>
      _isNotFound(failure) || failure.code == ApiErrorCode.checkInNotAllowed;

  Future<void> _act() async {
    final booking = _booking;
    final credential = _credential;
    if (booking == null || credential == null || _isBusy) return;
    final desk = ref.read(gateDeskProvider);
    final out = _out;
    try {
      final Booking done;
      if (out) {
        final choice = await confirmCheckOut(context, booking);
        if (choice == null || !mounted) return;
        setState(() => _phase = _Phase.acting);
        done = await desk.checkOut(credential, choice);
      } else {
        setState(() => _phase = _Phase.acting);
        done = await desk.checkIn(credential);
      }
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _phase = _Phase.done;
        _booking = done;
      });
      _readyTimer = Timer(AppMotion.gateReady, _ready);
    } on ApiException catch (failure) {
      _fail(failure, out: out, byVehicle: credential.isVehicle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final facilities = ref.watch(gateFacilitiesProvider);
    final facility = ref.watch(currentGateFacilityProvider);
    final plateReader = ref.watch(plateReaderProvider);
    final booking = _booking;

    if (facilities.hasValue && facility == null) {
      return AppScaffold(
        title: l10n.attendantTabGate,
        body: EmptyState(
          icon: Icons.lock_outline,
          title: l10n.gateNoFacilitiesTitle,
          body: l10n.gateNoFacilitiesBody,
        ),
      );
    }

    return AppScaffold(
      title: l10n.attendantTabGate,
      actions: const [GateFacilityChip()],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.md(),
          if (facility != null) ...[
            Text(
              l10n.gateAt(facility.name),
              style: context.text.bodySmall.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
            const Gap.sm(),
            _FreeSpaces(lotId: facility.id),
          ],
          const Gap.md(),
          switch (_phase) {
            _Phase.ready => const _ReadyPrompt(),
            _Phase.finding => _Finding(label: l10n.gateLooking),
            _Phase.failed => _Outcome(
              success: false,
              title: l10n.gateFailedTitle,
              lines: [?_error],
            ),
            _Phase.found ||
            _Phase.acting => _BookingCard(booking: booking!, out: _out),
            _Phase.done => _Outcome(
              success: true,
              title: _out ? l10n.gateCheckedOutTitle : l10n.gateCheckedInTitle,
              lines: [
                booking?.vehicle?.registrationNumber ?? booking!.reference,
                if (!_out && booking?.spaceLabel != null)
                  l10n.gateBayLine(booking!.spaceLabel!),
              ],
            ),
          },
          const Gap.lg(),
          if (_phase == _Phase.found || _phase == _Phase.acting) ...[
            PrimaryButton(
              label: _out ? l10n.gateCheckOut : l10n.gateCheckIn,
              isLoading: _phase == _Phase.acting,
              onPressed: _act,
            ),
            const Gap.sm(),
            TextAction(
              label: l10n.actionCancel,
              onPressed: _phase == _Phase.acting ? null : _ready,
            ),
          ] else if (_phase == _Phase.done)
            PrimaryButton(label: l10n.gateNextCar, onPressed: _ready)
          else ...[
            _BigAction(
              icon: Icons.qr_code_scanner,
              label: l10n.gateScanQr,
              primary: true,
              onPressed: _isBusy ? null : _scanQr,
            ),
            if (plateReader != null) ...[
              const Gap.md(),
              _BigAction(
                icon: Icons.document_scanner_outlined,
                label: l10n.gateScanPlateAction,
                onPressed: _isBusy ? null : () => _scanPlate(plateReader),
              ),
            ],
            if (facility != null &&
                ref.watch(gateAccessProvider).parkWalkIns) ...[
              const Gap.md(),
              _BigAction(
                icon: Icons.directions_car_outlined,
                label: l10n.gateWalkInBig,
                onPressed: _isBusy
                    ? null
                    : () => parkWalkIn(context, facility.id),
              ),
            ],
            const Gap.md(),
            SecondaryButton(
              label: l10n.gateEnterCodeAction,
              onPressed: _isBusy ? null : _enter,
            ),
          ],
          const Gap.xl(),
        ],
      ),
    );
  }
}

/// Free spaces at a glance, so the guard knows before letting a car in.
/// Tapping it opens the Inside tab with the full counts and parked cars.
class _FreeSpaces extends ConsumerWidget {
  const _FreeSpaces({required this.lotId});

  final String lotId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(occupancyProvider(lotId)).valueOrNull;
    if (value == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final text = context.text;
    final total = value.total;
    final tone = context.colors.tone(
      total.isFull ? StatusTone.danger : StatusTone.success,
    );

    return Material(
      color: tone.container,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () => context.go(Routes.gateInside),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: MergeSemantics(
            child: Row(
              children: [
                Icon(Icons.local_parking, color: tone.strong),
                const Gap.md(),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        total.isFull
                            ? l10n.gateNoSpaceFree
                            : l10n.gateFreeSpaces(
                                total.freeNow,
                                total.capacity,
                              ),
                        style: text.h3.copyWith(color: tone.strong),
                      ),
                      Text(
                        l10n.gateFreeSpacesLine(
                          total.parkedNow,
                          total.bookedUpcoming,
                        ),
                        style: text.bodySmall.copyWith(color: tone.strong),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: tone.strong),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A tall, full-width action for the gate: easy to hit one-handed.
class _BigAction extends StatelessWidget {
  const _BigAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.control),
    );
    const size = Size.fromHeight(AppSize.gateActionHeight);
    final textStyle = context.text.button;

    return primary
        ? FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: size,
              shape: shape,
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              textStyle: textStyle,
            ),
            onPressed: onPressed,
            icon: Icon(icon),
            label: Text(label),
          )
        : OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: size,
              shape: shape,
              foregroundColor: colors.primary,
              side: BorderSide(color: colors.border),
              textStyle: textStyle,
            ),
            onPressed: onPressed,
            icon: Icon(icon),
            label: Text(label),
          );
  }
}

class _ReadyPrompt extends StatelessWidget {
  const _ReadyPrompt();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;

    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.gateReadyTitle, style: text.h2),
          const Gap.xs(),
          Text(
            l10n.gateReadyBody,
            style: text.body.copyWith(color: context.colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Finding extends StatelessWidget {
  const _Finding({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Row(
      children: [
        const SizedBox.square(
          dimension: AppSize.spinner,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const Gap.md(),
        Expanded(child: Text(label, style: context.text.body)),
      ],
    ),
  );
}

/// Done or not done, big and plain, with what to know next.
class _Outcome extends StatelessWidget {
  const _Outcome({
    required this.success,
    required this.title,
    required this.lines,
  });

  final bool success;
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final tone = context.colors.tone(
      success ? StatusTone.success : StatusTone.danger,
    );
    final text = context.text;

    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tone.container,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                success ? Icons.check_circle : Icons.error_outline,
                size: AppSize.gateResultIcon,
                color: tone.strong,
              ),
              const Gap.md(),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: text.h2.copyWith(color: tone.strong)),
                    for (final line in lines) ...[
                      const Gap.xs(),
                      Text(line, style: text.body.copyWith(color: tone.strong)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The booking found: the plate big, then where, when, who and what to
/// collect.
class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.out});

  final Booking booking;
  final bool out;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final overstay = booking.overstay;
    final name = booking.customerFirstName;

    Widget line(String value) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.xs),
      child: Text(
        value,
        style: text.body.copyWith(color: colors.textSecondary),
      ),
    );

    final (
      StatusTone tone,
      String paid,
    ) = switch (booking.bookingPaymentStatus) {
      'paid_online' => (StatusTone.success, l10n.gatePaidOnline),
      'collected_at_facility' => (StatusTone.success, l10n.gatePaidAtFacility),
      _ => (StatusTone.warning, l10n.gatePayAtExit),
    };

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              StatusChip(
                tone: out ? StatusTone.info : StatusTone.available,
                label: out ? l10n.gateStatusParked : l10n.gateStatusArriving,
              ),
              StatusChip(tone: tone, label: paid),
            ],
          ),
          const Gap.md(),
          Text(
            booking.vehicle?.registrationNumber ?? booking.reference,
            style: text.display,
          ),
          if (booking.vehicle?.description case final description?)
            line(description),
          line(booking.parkingLot.name),
          line(
            l10n.gateChooseBookingTimes(
              FacilityTime.dayAndTime(
                booking.startAt,
                booking.timezone,
                locale,
              ),
              FacilityTime.time(booking.endAt, booking.timezone, locale),
            ),
          ),
          if (name != null) line(l10n.gateCustomerName(name)),
          if (booking.spaceLabel case final bay?) line(l10n.gateBayLine(bay)),
          if (out && booking.paymentDueAtFacility)
            line(l10n.gateCollectBooking(formatMoney(booking.total))),
          if (out && overstay != null)
            line(
              l10n.gateCollectOverstay(
                overstay.minutes,
                formatMoney(Money(overstay.totalAmount, booking.currency)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Typing what the customer shows: their code (with the plate, if the
/// attendant wants it checked), or the car's number.
class _EnterSheet extends StatefulWidget {
  const _EnterSheet();

  @override
  State<_EnterSheet> createState() => _EnterSheetState();
}

class _EnterSheetState extends State<_EnterSheet> {
  final _value = TextEditingController();
  final _plate = TextEditingController();
  bool _byVehicle = false;
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _plate.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    if (_byVehicle) {
      final number = PlateNumbers.normalise(_value.text);
      if (number.isEmpty) {
        setState(() => _error = l10n.gateVehicleEmpty);
        return;
      }
      Navigator.of(context).pop(GateCredential.vehicle(number));
      return;
    }
    final code = _value.text.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    if (code.isEmpty) {
      setState(() => _error = l10n.ownerCheckInEmpty);
      return;
    }
    final plate = PlateNumbers.normalise(_plate.text);
    Navigator.of(context).pop(
      GateCredential.code(code, vehicleNumber: plate.isEmpty ? null : plate),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final formatters = [
      FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
      LengthLimitingTextInputFormatter(16),
    ];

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
            Text(l10n.gateEnterTitle, style: context.text.h2),
            const Gap.md(),
            AppSegmentedControl<bool>(
              segments: [(false, l10n.gateByCode), (true, l10n.gateByVehicle)],
              selected: _byVehicle,
              onChanged: (byVehicle) => setState(() {
                _byVehicle = byVehicle;
                _error = null;
              }),
            ),
            const Gap.md(),
            AppTextField(
              label: _byVehicle
                  ? l10n.gateVehicleLabel
                  : l10n.ownerCheckInCodeLabel,
              hintText: _byVehicle
                  ? l10n.gateVehicleHint
                  : l10n.ownerCheckInCodeHint,
              errorText: _error,
              controller: _value,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              textInputAction: _byVehicle
                  ? TextInputAction.done
                  : TextInputAction.next,
              inputFormatters: formatters,
              onSubmitted: (_) => _byVehicle ? _submit() : null,
            ),
            if (!_byVehicle) ...[
              const Gap.md(),
              AppTextField(
                label: l10n.gateConfirmPlateLabel,
                hintText: l10n.gateVehicleHint,
                helperText: l10n.gateConfirmPlateHelp,
                controller: _plate,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                inputFormatters: formatters,
                onSubmitted: (_) => _submit(),
              ),
            ],
            const Gap.lg(),
            PrimaryButton(label: l10n.gateFindBooking, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
