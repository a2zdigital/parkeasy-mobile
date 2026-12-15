import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/time/facility_time.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// Sends [credential] with [send]. When a vehicle number matches several
/// bookings (`VEHICLE_HAS_SEVERAL_BOOKINGS`), lists them for the person at
/// the gate and sends the number again with the one they choose.
///
/// [onChoosing] is told when the list opens (true) and closes (false), so
/// the screen shows no spinner while the person reads.
///
/// Returns the answer and the credential that got it, or null when the
/// person backed out of choosing. Every other failure is thrown.
Future<(T, GateCredential)?> sendChoosingBooking<T>(
  BuildContext context,
  GateCredential credential,
  Future<T> Function(GateCredential credential) send, {
  void Function(bool choosing)? onChoosing,
}) async {
  try {
    return (await send(credential), credential);
  } on ApiException catch (failure) {
    final choices = GateBookingChoice.listedIn(failure);
    if (failure.code != ApiErrorCode.vehicleHasSeveralBookings ||
        !credential.isVehicle ||
        choices.isEmpty ||
        !context.mounted) {
      rethrow;
    }
    onChoosing?.call(true);
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ChooseBookingSheet(choices: choices),
    );
    onChoosing?.call(false);
    if (id == null) return null;
    final chosen = credential.forBooking(id);
    return (await send(chosen), chosen);
  }
}

/// The bookings one vehicle number matched: reference, facility and times.
class ChooseBookingSheet extends StatelessWidget {
  const ChooseBookingSheet({required this.choices, super.key});

  final List<GateBookingChoice> choices;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = context.text;
    final colors = context.colors;
    final locale = Localizations.localeOf(context).toLanguageTag();
    // The list carries no time zone; facilities use the default one.
    String at(DateTime instant) =>
        FacilityTime.dayAndTime(instant, FacilityTime.defaultZone, locale);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSize.screenPadding,
          0,
          AppSize.screenPadding,
          AppSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.gateChooseBookingTitle, style: text.h2),
            const Gap.xs(),
            Text(
              l10n.gateChooseBookingBody,
              style: text.body.copyWith(color: colors.textSecondary),
            ),
            const Gap.md(),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.5,
              ),
              child: SingleChildScrollView(
                child: AppListGroup(
                  children: [
                    for (final choice in choices)
                      AppListRow(
                        icon: Icons.confirmation_number_outlined,
                        title: choice.reference,
                        subtitle: [
                          ?choice.parkingLotName,
                          if (choice.startAt case final start?)
                            choice.endAt == null
                                ? at(start)
                                : l10n.gateChooseBookingTimes(
                                    at(start),
                                    at(choice.endAt!),
                                  ),
                        ].join('\n'),
                        onTap: () => Navigator.of(context).pop(choice.id),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
