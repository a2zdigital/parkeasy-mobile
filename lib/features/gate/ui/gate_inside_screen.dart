import 'dart:async';

import 'package:app/core/api/api_exception.dart';
import 'package:app/core/money/money_format.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/core/widgets/app_scaffold.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/cursor_list_view.dart';
import 'package:app/core/widgets/state_views.dart';
import 'package:app/core/widgets/status_chip.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/data/guard_session.dart';
import 'package:app/features/gate/state/gate_desk.dart';
import 'package:app/features/gate/state/gate_lists.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/features/gate/ui/check_out_confirm_sheet.dart';
import 'package:app/features/gate/ui/gate_error_text.dart';
import 'package:app/features/gate/ui/gate_facility_chip.dart';
import 'package:app/features/gate/ui/occupancy_card.dart';
import 'package:app/features/gate/ui/walk_in_check_out_sheet.dart';
import 'package:app/features/gate/ui/walk_in_panel.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Gate mode's Inside tab: how full the facility is, and every vehicle
/// parked there now (bookings and walk-ins), searchable by plate, each with
/// how long it has been in and Check out.
class GateInsideScreen extends ConsumerStatefulWidget {
  const GateInsideScreen({super.key});

  @override
  ConsumerState<GateInsideScreen> createState() => _GateInsideScreenState();
}

class _GateInsideScreenState extends ConsumerState<GateInsideScreen> {
  final _search = TextEditingController();
  String? _busyId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _say(String message) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _checkOut(Booking booking) async {
    if (_busyId != null) return;
    final l10n = context.l10n;
    if (booking.isWalkIn) {
      await showWalkInCheckOutSheet(
        context,
        lotId: booking.parkingLot.id,
        booking: booking,
      );
      return;
    }
    final plate = booking.vehicle?.registrationNumber;
    if (plate == null) return;
    final desk = ref.read(gateDeskProvider);
    final credential = GateCredential.vehicle(
      PlateNumbers.normalise(plate),
      bookingId: booking.id,
    );
    setState(() => _busyId = booking.id);
    try {
      // Read again first: what is owed now, not when the list loaded.
      final fresh = await desk.findForCheckOut(credential);
      if (!mounted) return;
      setState(() => _busyId = null);
      final choice = await confirmCheckOut(context, fresh);
      if (choice == null || !mounted) return;
      setState(() => _busyId = booking.id);
      await desk.checkOut(credential, choice);
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      _say(l10n.gateCheckedOut(plate));
    } on ApiException catch (failure) {
      if (!mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      _say(gateErrorText(l10n, failure, out: true, byVehicle: true));
      ref.invalidate(insideListProvider);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final facility = ref.watch(currentGateFacilityProvider);
    final list = ref.watch(insideListProvider);
    final searching = ref.watch(insideSearchProvider).isNotEmpty;
    final now = ref.watch(clockProvider)();

    return AppScaffold(
      title: l10n.attendantTabInside,
      actions: const [GateFacilityChip()],
      scrollable: false,
      floatingAction: const GateWalkInButton(),
      body: facility == null
          ? const SizedBox.shrink()
          : !ref.watch(gateAccessProvider).seeParked
          ? EmptyState(
              icon: Icons.lock_outline,
              title: l10n.guardNoAccessTitle,
              body: l10n.guardNoAccessBody,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Gap.md(),
                AppTextField(
                  label: l10n.insideSearchLabel,
                  hintText: l10n.gateVehicleHint,
                  controller: _search,
                  prefixIcon: const Icon(Icons.search),
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.search,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'[A-Za-z0-9 \-]'),
                    ),
                    LengthLimitingTextInputFormatter(16),
                  ],
                  onChanged: (value) =>
                      ref.read(insideSearchProvider.notifier).state =
                          PlateNumbers.normalise(value),
                ),
                Expanded(
                  child: CursorListView<Booking>(
                    state: list,
                    onRefresh: () async {
                      refreshWalkIns(ref, facility.id);
                      await ref.read(insideListProvider.notifier).load();
                    },
                    onLoadMore: ref.read(insideListProvider.notifier).loadMore,
                    header: OccupancyCard(lotId: facility.id),
                    empty: searching
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpace.lg,
                            ),
                            child: Text(
                              l10n.insideSearchEmpty,
                              style: context.text.body.copyWith(
                                color: context.colors.textSecondary,
                              ),
                            ),
                          )
                        : EmptyState(
                            icon: Icons.local_parking_outlined,
                            title: l10n.insideEmptyTitle,
                            body: l10n.insideEmptyBody,
                          ),
                    itemBuilder: (context, booking) => _InsideRow(
                      booking: booking,
                      now: now,
                      isBusy: _busyId == booking.id,
                      onCheckOut: () => _checkOut(booking),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _InsideRow extends StatelessWidget {
  const _InsideRow({
    required this.booking,
    required this.now,
    required this.isBusy,
    required this.onCheckOut,
  });

  final Booking booking;
  final DateTime now;
  final bool isBusy;
  final VoidCallback onCheckOut;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final since = booking.checkedInAt ?? booking.startAt;
    final plate = booking.vehicle?.registrationNumber;
    final due = booking.due;
    final canCheckOut = booking.isWalkIn || plate != null;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(plate ?? booking.reference, style: text.h2),
                    ),
                    StatusChip(
                      tone: booking.isWalkIn
                          ? StatusTone.neutral
                          : StatusTone.info,
                      label: booking.isWalkIn
                          ? l10n.insideSourceWalkIn
                          : l10n.insideSourceApp,
                    ),
                  ],
                ),
                const Gap.xs(),
                Text(
                  l10n.walkInParkedFor(
                    parkedForText(l10n, now.toUtc().difference(since)),
                  ),
                  style: text.bodySmall.copyWith(color: colors.textSecondary),
                ),
                if (booking.customerFirstName case final name?)
                  Text(
                    l10n.gateCustomerName(name),
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
                if (due != null)
                  Text(
                    l10n.insideToCollect(formatMoney(due)),
                    style: text.body.copyWith(color: colors.warning.strong),
                  ),
                if (!canCheckOut)
                  Text(
                    l10n.insideNeedsCode,
                    style: text.bodySmall.copyWith(color: colors.textSecondary),
                  ),
              ],
            ),
          ),
          if (canCheckOut) ...[
            const Gap.sm(),
            SecondaryButton(
              label: l10n.gateCheckOut,
              isLoading: isBusy,
              onPressed: onCheckOut,
            ),
          ],
        ],
      ),
    );
  }
}
