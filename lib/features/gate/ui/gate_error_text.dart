import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/l10n/l10n.dart';

/// What the gate says when a check-in or check-out (or finding the booking
/// for one) failed. [out] is true for a check-out; [byVehicle] when the
/// booking was asked for by its number plate.
String gateErrorText(
  AppLocalizations l10n,
  ApiException failure, {
  required bool out,
  bool byVehicle = false,
}) => switch (failure.code) {
  ApiErrorCode.validationFailed when byVehicle => l10n.errVehicleNumberInvalid,
  ApiErrorCode.vehiclePlateMismatch => l10n.errVehiclePlateMismatch,
  ApiErrorCode.checkInCodeNotFound => l10n.gateCodeNotFound,
  ApiErrorCode.checkOutCodeNotFound => l10n.errCheckOutCodeNotFound,
  ApiErrorCode.gatePassExpired => l10n.errGatePassExpired,
  ApiErrorCode.alreadyCheckedOut => l10n.errAlreadyCheckedOut,
  ApiErrorCode.checkInCodeAtCheckOut => l10n.errCheckInCodeAtCheckOut,
  ApiErrorCode.extraTimeAlreadyCollected => l10n.errAlreadyCheckedOut,
  // The server or the connection failed: nothing was completed, and the
  // person can try again.
  ApiErrorCode.network when out => l10n.errCheckOutFailed,
  ApiErrorCode.timeout when out => l10n.errCheckOutTimeout,
  ApiErrorCode.internalError ||
  ApiErrorCode.serviceUnavailable ||
  ApiErrorCode.unknown when out => l10n.errCheckOutServer,
  ApiErrorCode.bookingPaymentRequired => l10n.errBookingPaymentRequired,
  ApiErrorCode.bookingPaymentAmountMismatch =>
    l10n.errBookingPaymentAmountMismatch,
  ApiErrorCode.extraTimeAmountChanged => l10n.errExtraTimeAmountChanged,
  ApiErrorCode.extraTimePaymentRequired => l10n.errExtraTimePaymentRequired,
  ApiErrorCode.checkOutNotAllowed => l10n.errCheckOutNotAllowed,
  ApiErrorCode.checkInNotAllowed || ApiErrorCode.invalidBookingState =>
    out ? l10n.errCheckOutNotAllowed : l10n.errCheckInNotAllowed,
  _ => l10n.describe(failure),
};
