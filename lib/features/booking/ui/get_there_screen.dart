import 'dart:async';

import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/maps/geo.dart';
import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/maps/route_map.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/booking/state/booking_details_notifier.dart';
import 'package:app/features/booking/state/booking_directions.dart';
import 'package:app/features/booking/ui/directions_action.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:app/features/parking_lot/data/models/parking_lot.dart';
import 'package:app/features/parking_lot/state/parking_lot_provider.dart';
import 'package:app/features/search/state/map_search_notifier.dart';
import 'package:app/features/search/ui/location_primer_sheet.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "Get there": the way from the phone to a booking's facility on a map,
/// with the code for the gate and a button into turn-by-turn navigation.
///
/// The line is straight and the time a rough estimate: a road route needs
/// a paid routing service, which is a separate decision. The position is
/// followed only while this screen is open and the app is in front, and
/// only after moving [distanceFilterMetres].
class GetThereScreen extends ConsumerStatefulWidget {
  const GetThereScreen({required this.bookingId, super.key});

  final String bookingId;

  static const int distanceFilterMetres = 20;

  @override
  ConsumerState<GetThereScreen> createState() => _GetThereScreenState();
}

class _GetThereScreenState extends ConsumerState<GetThereScreen> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<DevicePosition>? _moves;
  MapPoint? _me;
  LocationFailure? _failure;
  bool _locating = false;

  /// Whether the position may be followed (permission given and read).
  bool _following = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: _stop,
      onResume: () {
        if (_following) _listen();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  /// Explains first when the permission is undecided, as Explore does;
  /// "Not now" or a refusal leaves the destination and navigation working.
  Future<void> _start() async {
    final location = ref.read(locationServiceProvider);
    if (ref.read(locationPrimerDeclinedProvider)) {
      setState(() => _failure = LocationFailure.denied);
      return;
    }
    final access = await location.access();
    if (!mounted) return;
    if (access == LocationAccess.deniedForever) {
      setState(() => _failure = LocationFailure.deniedForever);
      return;
    }
    if (access == LocationAccess.undecided) {
      final allow = await showLocationPrimerSheet(context);
      if (!mounted) return;
      if (!allow) {
        ref.read(locationPrimerDeclinedProvider.notifier).state = true;
        setState(() => _failure = LocationFailure.denied);
        return;
      }
    }
    await _locate();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _failure = null;
    });
    try {
      final position = await ref.read(locationServiceProvider).current();
      if (!mounted) return;
      setState(() {
        _locating = false;
        _me = (latitude: position.latitude, longitude: position.longitude);
        _following = true;
      });
      _listen();
    } on LocationException catch (error) {
      if (mounted) {
        setState(() {
          _locating = false;
          _failure = error.failure;
        });
      }
    }
  }

  void _listen() {
    _moves?.cancel();
    _moves = ref
        .read(locationServiceProvider)
        .watch(distanceFilterMetres: GetThereScreen.distanceFilterMetres)
        .listen((position) {
          if (mounted) {
            setState(
              () => _me = (
                latitude: position.latitude,
                longitude: position.longitude,
              ),
            );
          }
        }, onError: (Object _) {});
  }

  void _stop() {
    _moves?.cancel();
    _moves = null;
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final details = ref.watch(bookingDetailsProvider(widget.bookingId));
    final booking = details.valueOrNull?.booking;
    final lot = booking == null
        ? null
        : ref.watch(parkingLotProvider(booking.parkingLot.id));

    Widget failed(Object error, VoidCallback retry) => AppScaffold(
      title: l10n.getThereTitle,
      body: Center(
        child: ErrorState(
          failure: error is ApiException
              ? error
              : const ApiException(code: ApiErrorCode.unknown),
          onRetry: retry,
        ),
      ),
    );

    if (details.hasError && booking == null) {
      return failed(
        details.error!,
        () => ref.invalidate(bookingDetailsProvider(widget.bookingId)),
      );
    }
    if (booking != null && lot != null && lot.hasError && !lot.hasValue) {
      return failed(
        lot.error!,
        () => ref.invalidate(parkingLotProvider(booking.parkingLot.id)),
      );
    }
    final facility = lot?.valueOrNull;
    if (booking == null || facility == null) {
      return AppScaffold(
        title: l10n.getThereTitle,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return _Loaded(
      booking: booking,
      lot: facility,
      me: _me,
      failure: _failure,
      locating: _locating,
      onAllowLocation: _start,
    );
  }
}

class _Loaded extends ConsumerWidget {
  const _Loaded({
    required this.booking,
    required this.lot,
    required this.me,
    required this.failure,
    required this.locating,
    required this.onAllowLocation,
  });

  final Booking booking;
  final ParkingLot lot;
  final MapPoint? me;
  final LocationFailure? failure;
  final bool locating;
  final VoidCallback onAllowLocation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final leaving = isLeaving(booking);
    final twoWheeler = isTwoWheeler(booking.vehicleType);
    final destination = facilityDestination(lot, leaving: leaving);
    final canMap = ref.watch(mapsAvailableProvider).valueOrNull ?? false;
    final me = this.me;
    final distance = me == null
        ? null
        : Geo.distanceMetres(me, destination.point);
    final arrived = distance != null && Geo.hasArrived(distance);
    final code = leaving ? booking.checkOutCode : booking.checkInCode;

    final places = [
      RoutePlace(
        id: 'facility',
        point: (latitude: lot.latitude, longitude: lot.longitude),
        title: lot.name,
        isDestination: destination.gate == null,
      ),
      for (final gate in lot.gates)
        if (gate.type == GateType.both ||
            gate.type == (leaving ? GateType.exit : GateType.entry))
          RoutePlace(
            id: 'gate-${gate.id}',
            point: (latitude: gate.latitude, longitude: gate.longitude),
            title: leaving
                ? l10n.getThereExitGate(gate.name)
                : l10n.getThereEntryGate(gate.name),
            isDestination: gate.id == destination.gate?.id,
          ),
    ];

    String distanceLabel(double metres) => metres < 1000
        ? l10n.distanceMetres(metres.round())
        : l10n.distanceKm((metres / 1000).toStringAsFixed(1));

    final Widget status;
    if (arrived) {
      status = AppBanner(
        tone: StatusTone.success,
        message: l10n.getThereArrived,
      );
    } else if (distance != null) {
      status = Text(
        l10n.getThereDistanceEta(
          distanceLabel(distance),
          Geo.approxTravelTime(distance, twoWheeler: twoWheeler).inMinutes,
        ),
        style: text.body.copyWith(fontWeight: FontWeight.w600),
      );
    } else if (locating) {
      status = Text(
        l10n.getThereLocating,
        style: text.bodySmall.copyWith(color: colors.textSecondary),
      );
    } else {
      status = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBanner(
            tone: StatusTone.neutral,
            message: l10n.getThereDistanceUnknown,
          ),
          if (failure == LocationFailure.deniedForever)
            TextAction(
              label: l10n.locationOpenSettings,
              onPressed: () => ref.read(locationServiceProvider).openSettings(),
            )
          else
            TextAction(
              label: l10n.getThereLocationAllow,
              onPressed: () {
                ref.read(locationPrimerDeclinedProvider.notifier).state = false;
                onAllowLocation();
              },
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.getThereTitle)),
      body: Column(
        children: [
          Expanded(
            child: canMap
                ? ref
                      .watch(routeMapViewProvider)
                      .build(
                        places: places,
                        destination: destination.point,
                        me: me,
                      )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.xl),
                      child: Text(
                        l10n.getThereNoMap,
                        textAlign: TextAlign.center,
                        style: text.body.copyWith(color: colors.textSecondary),
                      ),
                    ),
                  ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: AppRadius.sheetTop,
              boxShadow: AppShadows.card(colors),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(lot.name, style: text.h3),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      '${FacilityTime.dayAndTime(booking.startAt, booking.timezone, locale)} – '
                      '${FacilityTime.time(booking.endAt, booking.timezone, locale)}',
                      style: text.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),
                    status,
                    if (code != null) ...[
                      const SizedBox(height: AppSpace.md),
                      Text(
                        leaving
                            ? l10n.getThereCheckOutCode
                            : l10n.getThereCheckInCode,
                        style: text.label.copyWith(color: colors.textSecondary),
                      ),
                      Semantics(
                        label: code.split('').join(' '),
                        excludeSemantics: true,
                        child: Text(
                          code,
                          style: text.display.copyWith(letterSpacing: 6),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpace.md),
                    PrimaryButton(
                      label: l10n.getThereStartNavigation,
                      onPressed: () => navigateToLot(
                        context,
                        ref,
                        lot,
                        vehicleType: booking.vehicleType,
                        leaving: leaving,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
