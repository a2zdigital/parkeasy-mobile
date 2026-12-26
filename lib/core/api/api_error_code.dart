/// Every error code the API documents, plus the failures that happen
/// before a response exists. Screens branch on this, never on a message.
///
/// A code the app does not know yet becomes [unknown]: the API may add
/// codes before the app is updated.
enum ApiErrorCode {
  // General
  validationFailed('VALIDATION_FAILED'),
  invalidQueryParameter('INVALID_QUERY_PARAMETER'),
  malformedRequest('MALFORMED_REQUEST'),
  unauthenticated('UNAUTHENTICATED'),
  forbidden('FORBIDDEN'),
  notFound('NOT_FOUND'),
  methodNotAllowed('METHOD_NOT_ALLOWED'),
  conflict('CONFLICT'),
  idempotencyKeyRequired('IDEMPOTENCY_KEY_REQUIRED'),
  idempotencyKeyReused('IDEMPOTENCY_KEY_REUSED'),
  requestInProgress('REQUEST_IN_PROGRESS'),
  providerCheckInProgress('PROVIDER_CHECK_IN_PROGRESS'),
  rateLimited('RATE_LIMITED'),
  appUpdateRequired('APP_UPDATE_REQUIRED'),
  apiVersionRetired('API_VERSION_RETIRED'),
  serviceUnavailable('SERVICE_UNAVAILABLE'),
  internalError('INTERNAL_ERROR'),

  // Identity
  otpInvalid('OTP_INVALID'),
  otpExpired('OTP_EXPIRED'),
  otpAttemptsExceeded('OTP_ATTEMPTS_EXCEEDED'),
  otpDeliveryFailed('OTP_DELIVERY_FAILED'),
  accountSuspended('ACCOUNT_SUSPENDED'),
  accountClosureNotAllowed('ACCOUNT_CLOSURE_NOT_ALLOWED'),

  // Parking
  ownerNotVerified('OWNER_NOT_VERIFIED'),
  ownerProfileNotFound('OWNER_PROFILE_NOT_FOUND'),
  ownerApplicationExists('OWNER_APPLICATION_EXISTS'),
  invalidReviewState('INVALID_REVIEW_STATE'),
  parkingLotIncomplete('PARKING_LOT_INCOMPLETE'),
  parkingLotUnderReview('PARKING_LOT_UNDER_REVIEW'),
  inventoryPoolExists('INVENTORY_POOL_EXISTS'),
  parkingLotLocationLocked('PARKING_LOT_LOCATION_LOCKED'),
  invalidRateCombination('INVALID_RATE_COMBINATION'),
  photoTooFarFromFacility('PHOTO_TOO_FAR_FROM_FACILITY'),
  photoTooOld('PHOTO_TOO_OLD'),

  // Availability and quote
  parkingLotNotBookable('PARKING_LOT_NOT_BOOKABLE'),
  outsideOperatingHours('OUTSIDE_OPERATING_HOURS'),
  vehicleTypeNotSupported('VEHICLE_TYPE_NOT_SUPPORTED'),
  invalidBookingWindow('INVALID_BOOKING_WINDOW'),

  // Booking
  slotUnavailable('SLOT_UNAVAILABLE'),
  quoteExpired('QUOTE_EXPIRED'),
  tooManyUnpaidBookings('TOO_MANY_UNPAID_BOOKINGS'),
  approvalRequired('APPROVAL_REQUIRED'),
  approvalExpired('APPROVAL_EXPIRED'),
  bookingExpired('BOOKING_EXPIRED'),
  invalidBookingState('INVALID_BOOKING_STATE'),
  cancellationNotAllowed('CANCELLATION_NOT_ALLOWED'),
  checkInNotAllowed('CHECK_IN_NOT_ALLOWED'),
  checkOutNotAllowed('CHECK_OUT_NOT_ALLOWED'),
  checkInCodeNotFound('CHECK_IN_CODE_NOT_FOUND'),
  checkOutCodeNotFound('CHECK_OUT_CODE_NOT_FOUND'),
  gatePassExpired('GATE_PASS_EXPIRED'),
  alreadyCheckedOut('ALREADY_CHECKED_OUT'),
  checkInCodeAtCheckOut('CHECK_IN_CODE_AT_CHECK_OUT'),
  extraTimePaymentRequired('EXTRA_TIME_PAYMENT_REQUIRED'),
  bookingPaymentRequired('BOOKING_PAYMENT_REQUIRED'),
  bookingPaymentAmountMismatch('BOOKING_PAYMENT_AMOUNT_MISMATCH'),
  extraTimeAmountChanged('EXTRA_TIME_AMOUNT_CHANGED'),
  extraTimeAlreadyCollected('EXTRA_TIME_ALREADY_COLLECTED'),

  // Numbered bays
  parkingSpaceInUse('PARKING_SPACE_IN_USE'),
  parkingSpaceUnavailable('PARKING_SPACE_UNAVAILABLE'),

  // Gate attendants
  attendantNotAllowed('ATTENDANT_NOT_ALLOWED'),

  // Gate guards (Guard ID and PIN)
  guardSignInFailed('GUARD_SIGN_IN_FAILED'),
  guardLocked('GUARD_LOCKED'),
  guardPaused('GUARD_PAUSED'),
  guardNotAllowed('GUARD_NOT_ALLOWED'),

  // Payment
  paymentPending('PAYMENT_PENDING'),
  paymentNotRequired('PAYMENT_NOT_REQUIRED'),
  paymentAlreadyCompleted('PAYMENT_ALREADY_COMPLETED'),
  paymentSignatureInvalid('PAYMENT_SIGNATURE_INVALID'),
  paymentModeNotSupported('PAYMENT_MODE_NOT_SUPPORTED'),
  paymentProviderUnavailable('PAYMENT_PROVIDER_UNAVAILABLE'),
  refundNotAllowed('REFUND_NOT_ALLOWED'),
  onsiteCollectionNotAllowed('ONSITE_COLLECTION_NOT_ALLOWED'),
  onsiteCollectionExists('ONSITE_COLLECTION_EXISTS'),

  // Places
  pincodeNotFound('PINCODE_NOT_FOUND'),
  pincodeLookupUnavailable('PINCODE_LOOKUP_UNAVAILABLE'),

  // Finance
  bankAccountCheckLimitReached('BANK_ACCOUNT_CHECK_LIMIT_REACHED'),
  payoutDestinationNotVerified('PAYOUT_DESTINATION_NOT_VERIFIED'),
  payoutExceedsBalance('PAYOUT_EXCEEDS_BALANCE'),
  payoutAlreadyOpen('PAYOUT_ALREADY_OPEN'),
  payoutNotReceivedWindowClosed('PAYOUT_NOT_RECEIVED_WINDOW_CLOSED'),
  upiIdNotFound('UPI_ID_NOT_FOUND'),
  bankAccountNotFound('BANK_ACCOUNT_NOT_FOUND'),
  ownerCheckReviewNotAllowed('OWNER_CHECK_REVIEW_NOT_ALLOWED'),

  // Vehicle
  vehicleNumberInvalid('VEHICLE_NUMBER_INVALID'),
  vehicleNotFoundAtRto('VEHICLE_NOT_FOUND_AT_RTO'),
  vehicleRcInactive('VEHICLE_RC_INACTIVE'),
  vehicleRcExpired('VEHICLE_RC_EXPIRED'),
  vehicleTypeNotAllowed('VEHICLE_TYPE_NOT_ALLOWED'),
  vehicleSizeRequired('VEHICLE_SIZE_REQUIRED'),
  vehicleAlreadyAdded('VEHICLE_ALREADY_ADDED'),
  vehicleLimitReached('VEHICLE_LIMIT_REACHED'),
  vehicleLookupLimitReached('VEHICLE_LOOKUP_LIMIT_REACHED'),
  rcCheckUnavailable('RC_CHECK_UNAVAILABLE'),
  vehicleNotFound('VEHICLE_NOT_FOUND'),
  vehicleTypeMismatch('VEHICLE_TYPE_MISMATCH'),
  vehicleTooLargeForSpace('VEHICLE_TOO_LARGE_FOR_SPACE'),
  vehicleNotVerified('VEHICLE_NOT_VERIFIED'),
  vehicleBookingNotFound('VEHICLE_BOOKING_NOT_FOUND'),
  vehicleHasSeveralBookings('VEHICLE_HAS_SEVERAL_BOOKINGS'),
  vehicleRelationshipFixed('VEHICLE_RELATIONSHIP_FIXED'),
  vehicleOwnerAlreadyChecked('VEHICLE_OWNER_ALREADY_CHECKED'),
  misuseReportNotAllowed('MISUSE_REPORT_NOT_ALLOWED'),
  vehicleNoOtherAccounts('VEHICLE_NO_OTHER_ACCOUNTS'),
  vehicleLinkRemoved('VEHICLE_LINK_REMOVED'),
  vehicleBlocked('VEHICLE_BLOCKED'),
  vehicleLinkSuspended('VEHICLE_LINK_SUSPENDED'),
  vehicleRcNotVerified('VEHICLE_RC_NOT_VERIFIED'),
  vehicleRelationshipRequired('VEHICLE_RELATIONSHIP_REQUIRED'),
  vehicleAlreadyBooked('VEHICLE_ALREADY_BOOKED'),
  vehiclePlateMismatch('VEHICLE_PLATE_MISMATCH'),

  // Raised by the app, not the API
  network(null),
  timeout(null),
  unknown(null);

  const ApiErrorCode(this.wire);

  /// The code as the API writes it; null for the app's own codes.
  final String? wire;

  static final Map<String, ApiErrorCode> _byWire = {
    for (final code in values)
      if (code.wire != null) code.wire!: code,
  };

  static ApiErrorCode fromWire(Object? value) =>
      _byWire[value] ?? ApiErrorCode.unknown;
}
