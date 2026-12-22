import 'package:app/core/api/api_client.dart';
import 'package:app/core/api/pagination.dart';
import 'package:app/core/files/located_photo.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/money/money.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/booking/data/models/booking.dart';
import 'package:app/features/booking/data/models/booking_source.dart';
import 'package:app/features/booking/data/models/booking_status.dart';
import 'package:app/features/gate/data/extra_time_payment.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/owner/data/models/digilocker_check.dart';
import 'package:app/features/owner/data/models/digilocker_start.dart';
import 'package:app/features/owner/data/models/earning_entry.dart';
import 'package:app/features/owner/data/models/gst_registration.dart';
import 'package:app/features/owner/data/models/onsite_collection_state.dart';
import 'package:app/features/owner/data/models/operating_hour_input.dart';
import 'package:app/features/owner/data/models/owner_application_input.dart';
import 'package:app/features/owner/data/models/owner_bank_account.dart';
import 'package:app/features/owner/data/models/owner_document.dart';
import 'package:app/features/owner/data/models/owner_earnings.dart';
import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/data/models/owner_parking_lot.dart';
import 'package:app/features/owner/data/models/owner_payout.dart';
import 'package:app/features/owner/data/models/owner_upi_id.dart';
import 'package:app/features/owner/data/models/parking_lot_input.dart';
import 'package:app/features/owner/data/models/parking_lot_options.dart';
import 'package:app/features/owner/data/models/parking_owner.dart';
import 'package:app/features/owner/data/models/parking_space.dart';
import 'package:app/features/owner/data/models/pincode_details.dart';
import 'package:app/features/parking_lot/data/models/allocation_mode.dart';
import 'package:app/features/parking_lot/data/models/facility_gate.dart';
import 'package:app/features/parking_lot/data/models/gate_type.dart';
import 'package:app/features/parking_lot/data/models/inventory_pool.dart';
import 'package:app/features/parking_lot/data/models/parking_photo.dart';
import 'package:app/features/parking_lot/data/models/rate_type.dart';
import 'package:app/features/vehicles/data/models/vehicle_size.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final ownerRepositoryProvider = Provider<OwnerRepository>(
  (ref) => OwnerRepository(ref.watch(apiClientProvider)),
);

/// What an owner can do to a booking at one of their facilities.
enum OwnerBookingAction {
  approve('approve'),
  reject('reject'),
  checkIn('check-in'),
  checkOut('check-out');

  const OwnerBookingAction(this.path);

  final String path;
}

class OwnerRepository {
  const OwnerRepository(this._api);

  final ApiClient _api;

  /// The signed-in user's owner application. Throws
  /// `OWNER_PROFILE_NOT_FOUND` when they have not applied.
  Future<ParkingOwner> application() async => ParkingOwner.fromJson(
    ApiClient.object(await _api.get('/owner/application')),
  );

  /// The documents sent with the application, oldest first.
  Future<List<OwnerDocument>> documents() async =>
      (await documentList()).documents;

  /// The documents, and what the identity service needs for each card.
  Future<({List<OwnerDocument> documents, IdentityRequirements identity})>
  documentList() async {
    final body = await _api.get('/owner/application/documents');
    final data = body['data'];
    final meta = body['meta'];
    final identity = meta is Map ? meta['identity'] : null;
    return (
      documents: [
        if (data is List)
          for (final item in data)
            if (item is Map)
              OwnerDocument.fromJson(Map<String, dynamic>.from(item)),
      ],
      identity: IdentityRequirements(
        panNeedsDateOfBirth:
            identity is Map && identity['pan_needs_date_of_birth'] == true,
        panAsksNameOnPan:
            identity is Map && identity['pan_asks_name_on_pan'] == true,
      ),
    );
  }

  /// Starts a DigiLocker check of the owner's Aadhaar. Sent only after the
  /// owner agreed to it; the server records the consent.
  Future<DigilockerStart> startAadhaarDigilocker({
    String? idempotencyKey,
  }) async => DigilockerStart.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/application/aadhaar-digilocker',
        body: {'consent': true},
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  /// Where the DigiLocker check [verificationId] stands.
  Future<DigilockerCheck> aadhaarDigilockerStatus(
    String verificationId,
  ) async => DigilockerCheck.fromJson(
    ApiClient.object(
      await _api.get('/owner/application/aadhaar-digilocker/$verificationId'),
    ),
  );

  Future<OwnerDocument> uploadDocument(
    OwnerDocumentType type,
    PickedFile file, {
    String? expiresOn,
    String? parkingLotId,
    String? documentNumber,
    String? identityKind,
    String? dateOfBirth,
    String? nameOnPan,
  }) async => OwnerDocument.fromJson(
    ApiClient.object(
      await _api.upload(
        '/owner/application/documents',
        field: 'document',
        file: file,
        fields: {
          'type': type.wire,
          'expires_on': ?expiresOn,
          'parking_lot_id': ?parkingLotId,
          'document_number': ?documentNumber,
          'identity_kind': ?identityKind,
          'date_of_birth': ?dateOfBirth,
          'name_on_pan': ?nameOnPan,
        },
      ),
    ),
  );

  /// Adds a PAN by its number alone, without a photo of the card: the
  /// identity service checks the number.
  Future<OwnerDocument> addPanNumber(
    String documentNumber, {
    String? dateOfBirth,
    String? nameOnPan,
  }) async => OwnerDocument.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/application/documents',
        body: {
          'type': OwnerDocumentType.identity.wire,
          'identity_kind': 'pan',
          'document_number': documentNumber,
          'date_of_birth': ?dateOfBirth,
          'name_on_pan': ?nameOnPan,
        },
      ),
    ),
  );

  /// The bank account the owner is paid to; null when none was given.
  Future<OwnerBankAccount?> bankAccount() async {
    final data = (await _api.get('/owner/bank-account'))['data'];
    return data is Map
        ? OwnerBankAccount.fromJson(Map<String, dynamic>.from(data))
        : null;
  }

  /// Gives or changes the bank account. The API checks it with the bank
  /// network before answering; the answer's status says what it found.
  Future<OwnerBankAccount> saveBankAccount({
    required String holderName,
    required String accountNumber,
    required String accountNumberConfirmation,
    required String ifsc,
    String? idempotencyKey,
  }) async => OwnerBankAccount.fromJson(
    ApiClient.object(
      await _api.put(
        '/owner/bank-account',
        body: {
          'account_holder_name': holderName,
          'account_number': accountNumber,
          'account_number_confirmation': accountNumberConfirmation,
          'ifsc': ifsc,
        },
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  /// Asks our team to check the bank account the automatic check could not
  /// confirm. Refused with `BANK_ACCOUNT_NOT_FOUND` when there is none,
  /// `OWNER_CHECK_REVIEW_NOT_ALLOWED` when it needs no review (or one is
  /// open), and `RATE_LIMITED`.
  Future<OwnerBankAccount> requestBankAccountReview() async =>
      OwnerBankAccount.fromJson(
        ApiClient.object(await _api.post('/owner/bank-account/manual-review')),
      );

  /// The UPI ID the owner can be paid to; null when none was given.
  Future<OwnerUpiId?> upiId() async {
    final data = (await _api.get('/owner/upi-id'))['data'];
    return data is Map
        ? OwnerUpiId.fromJson(Map<String, dynamic>.from(data))
        : null;
  }

  /// Gives or replaces the UPI ID. The API checks it live, by sending a
  /// small amount to it, before answering; the status says what it found.
  Future<OwnerUpiId> saveUpiId(String upiId, {String? idempotencyKey}) async =>
      OwnerUpiId.fromJson(
        ApiClient.object(
          await _api.put(
            '/owner/upi-id',
            body: {'upi_id': upiId},
            idempotencyKey: idempotencyKey,
          ),
        ),
      );

  /// Checks the UPI ID on file again. Refused with UPI_ID_NOT_FOUND when
  /// there is none.
  Future<OwnerUpiId> verifyUpiId({String? idempotencyKey}) async =>
      OwnerUpiId.fromJson(
        ApiClient.object(
          await _api.post(
            '/owner/upi-id/verify',
            idempotencyKey: idempotencyKey,
          ),
        ),
      );

  /// Asks our team to check the UPI ID. Refused like
  /// [requestBankAccountReview], with `UPI_ID_NOT_FOUND` when there is none.
  Future<OwnerUpiId> requestUpiIdReview() async => OwnerUpiId.fromJson(
    ApiClient.object(await _api.post('/owner/upi-id/manual-review')),
  );

  /// Removes the UPI ID. Refused with UPI_ID_NOT_FOUND when there is none.
  Future<void> removeUpiId() => _api.delete('/owner/upi-id');

  /// Refused with INVALID_REVIEW_STATE once the application is approved.
  Future<void> deleteDocument(String id) =>
      _api.delete('/owner/application/documents/$id');

  /// Sends the whole owner-details screen at once. The API checks the PAN,
  /// the bank account and the optional UPI ID and GSTIN, and answers with
  /// each field's result. [idempotencyKey] is the same for every retry of
  /// one attempt, so a lost answer cannot run the paid checks twice.
  Future<OwnerOnboardingResult> submitOnboarding(
    OwnerOnboardingInput input, {
    required String idempotencyKey,
  }) async => OwnerOnboardingResult.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/onboarding',
        body: input.toJson(),
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  Future<ParkingOwner> apply(OwnerApplicationInput input) async =>
      ParkingOwner.fromJson(
        ApiClient.object(
          await _api.post('/owner/application', body: input.toJson()),
        ),
      );

  /// Bookings at the owner's facilities, newest first.
  Future<CursorPage<Booking>> bookings({
    BookingStatus? status,
    String? reference,
    BookingSource? source,
    String? cursor,
  }) async => CursorPage.fromJson(
    await _api.get(
      '/owner/bookings',
      query: {
        'filter[status]': status?.wire,
        'filter[reference]': reference,
        'filter[source]': source?.wire,
        'cursor': cursor,
      },
    ),
    Booking.fromJson,
  );

  Future<Booking> booking(String id) async =>
      Booking.fromJson(ApiClient.object(await _api.get('/owner/bookings/$id')));

  /// Gate check-out by the customer's code or the vehicle's number.
  /// Throws `CHECK_OUT_CODE_NOT_FOUND` (or `VEHICLE_BOOKING_NOT_FOUND`) when
  /// nothing at the owner's facilities matches.
  Future<Booking> checkOutAtGate(
    GateCredential credential, [
    CheckOutChoice choice = const CheckOutChoice(),
  ]) async => Booking.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/check-out',
        body: {...credential.toJson(), ...choice.toJson()},
      ),
    ),
  );

  /// Finds the parked booking for a code or number; changes nothing.
  Future<Booking> verifyCheckOut(GateCredential credential) async =>
      Booking.fromJson(
        ApiClient.object(
          await _api.post('/owner/check-out/verify', body: credential.toJson()),
        ),
      );

  /// Gate check-in by the code the customer shows (spaces, dashes and case
  /// do not matter) or the vehicle's number. Throws
  /// `VEHICLE_HAS_SEVERAL_BOOKINGS` when a number matches several.
  Future<Booking> checkInAtGate(GateCredential credential) async =>
      Booking.fromJson(
        ApiClient.object(
          await _api.post('/owner/check-in', body: credential.toJson()),
        ),
      );

  Future<Booking> act(
    String id,
    OwnerBookingAction action, {
    CheckOutChoice choice = const CheckOutChoice(),
  }) async => Booking.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/bookings/$id/${action.path}',
        body: choice.toJson(),
      ),
    ),
  );

  /// What is due at the facility for a booking, and whether it was taken.
  Future<OnsiteCollectionState> collection(String id) async =>
      OnsiteCollectionState.fromJson(
        ApiClient.object(await _api.get('/owner/bookings/$id/collection')),
      );

  /// Records that the customer paid the booking's total at the facility.
  Future<void> recordCollection(String id) => _api.post(
    '/owner/bookings/$id/collection',
    body: const <String, Object?>{},
  );

  Future<CursorPage<OwnerParkingLot>> facilities({String? cursor}) async =>
      CursorPage.fromJson(
        await _api.get('/owner/parking-lots', query: {'cursor': cursor}),
        OwnerParkingLot.fromJson,
      );

  Future<OwnerEarnings> earnings() async => OwnerEarnings.fromJson(
    ApiClient.object(await _api.get('/owner/earnings')),
  );

  /// The owner's payout requests, newest first. Read-only.
  Future<CursorPage<OwnerPayout>> payouts({String? cursor}) async =>
      CursorPage.fromJson(
        await _api.get('/owner/payouts', query: {'cursor': cursor}),
        OwnerPayout.fromJson,
      );

  /// One of the owner's payouts.
  Future<OwnerPayout> payout(String id) async => OwnerPayout.fromJson(
    ApiClient.object(await _api.get('/owner/payouts/$id')),
  );

  /// Asks for [amount] of the balance to be paid by [method]: to the
  /// verified bank account or the usable UPI ID. [idempotencyKey] is the
  /// same for every retry of one attempt, so a lost answer cannot create
  /// two requests.
  Future<OwnerPayout> withdraw({
    required Money amount,
    required String idempotencyKey,
    PayoutMethod method = PayoutMethod.bankTransfer,
    String? note,
  }) async => OwnerPayout.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/payouts',
        body: {'amount': amount.toWire(), 'method': method.wire, 'note': ?note},
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  /// Reports that a paid payout did not arrive. Refused with
  /// PAYOUT_NOT_RECEIVED_WINDOW_CLOSED once the window has passed.
  Future<OwnerPayout> reportPayoutNotReceived(
    String id, {
    String? note,
  }) async => OwnerPayout.fromJson(
    ApiClient.object(
      await _api.post('/owner/payouts/$id/not-received', body: {'note': ?note}),
    ),
  );

  Future<CursorPage<EarningEntry>> earningEntries({String? cursor}) async =>
      CursorPage.fromJson(
        await _api.get('/owner/earnings/entries', query: {'cursor': cursor}),
        EarningEntry.fromJson,
      );

  // GST ------------------------------------------------------------------

  Future<List<GstRegistration>> gstRegistrations() async {
    final data = (await _api.get('/owner/gst-registrations'))['data'];
    return (data as List<dynamic>)
        .map((item) => GstRegistration.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  /// Only the GSTIN is needed: the API compares the business name with the
  /// GST records itself.
  Future<GstRegistration> addGstRegistration({
    required String gstin,
    String? idempotencyKey,
  }) async => GstRegistration.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/gst-registrations',
        body: {'gstin': gstin},
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  // Addresses --------------------------------------------------------------

  /// India's states and union territories, alphabetically. A facility's
  /// state must be one of them.
  Future<List<String>> states() async {
    final data = (await _api.get('/places/states'))['data'];
    return [
      if (data is List)
        for (final name in data)
          if (name is String) name,
    ];
  }

  /// The state and places of a 6-digit pincode. Throws `PINCODE_NOT_FOUND`,
  /// or `PINCODE_LOOKUP_UNAVAILABLE` when the data cannot be reached.
  Future<PincodeDetails> pincode(String pincode) async =>
      PincodeDetails.fromJson(
        ApiClient.object(await _api.get('/places/pincodes/$pincode')),
      );

  // Facility editing -------------------------------------------------------

  /// The choices offered when creating or editing a facility.
  Future<ParkingLotOptions> facilityOptions() async =>
      ParkingLotOptions.fromJson(
        ApiClient.object(await _api.get('/owner/parking-lot-options')),
      );

  Future<OwnerParkingLot> facility(String id) async => OwnerParkingLot.fromJson(
    ApiClient.object(await _api.get('/owner/parking-lots/$id')),
  );

  /// Creates a draft. It is not visible to customers until it has been
  /// submitted and approved.
  Future<OwnerParkingLot> createFacility(ParkingLotInput input) async =>
      OwnerParkingLot.fromJson(
        ApiClient.object(
          await _api.post('/owner/parking-lots', body: input.toJson()),
        ),
      );

  Future<OwnerParkingLot> updateFacility(
    String id,
    ParkingLotInput input,
  ) async => OwnerParkingLot.fromJson(
    ApiClient.object(
      await _api.patch('/owner/parking-lots/$id', body: input.toJson()),
    ),
  );

  /// Deletes a facility that was never submitted. The API refuses any
  /// other with `INVALID_REVIEW_STATE`.
  Future<void> deleteFacility(String id) =>
      _api.delete('/owner/parking-lots/$id');

  /// Pauses or resumes a facility. A paused facility is hidden from
  /// search and takes no new bookings; existing bookings stay.
  Future<OwnerParkingLot> setFacilityPaused(
    String id, {
    required bool paused,
  }) async => OwnerParkingLot.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/parking-lots/$id/${paused ? 'pause' : 'resume'}',
        body: const <String, Object?>{},
      ),
    ),
  );

  /// Adds a photo taken at the facility, with where and when; it goes
  /// last. Returns the facility with its photos. Refused with
  /// `PHOTO_TOO_FAR_FROM_FACILITY` or `PHOTO_TOO_OLD`.
  Future<OwnerParkingLot> addPhoto(String id, LocatedPhoto photo) async =>
      OwnerParkingLot.fromJson(
        ApiClient.object(
          await _api.upload(
            '/owner/parking-lots/$id/photos',
            field: 'photo',
            file: photo.file,
            fields: photo.fields(),
          ),
        ),
      );

  /// Puts every photo of the facility in this order.
  Future<OwnerParkingLot> reorderPhotos(
    String id,
    List<String> photoIds,
  ) async => OwnerParkingLot.fromJson(
    ApiClient.object(
      await _api.put(
        '/owner/parking-lots/$id/photos/order',
        body: {'photo_ids': photoIds},
      ),
    ),
  );

  Future<OwnerParkingLot> deletePhoto(String id, String photoId) async =>
      OwnerParkingLot.fromJson(
        ApiClient.object(
          await _api.delete('/owner/parking-lots/$id/photos/$photoId'),
        ),
      );

  // Gates -------------------------------------------------------------------

  Future<List<FacilityGate>> gates(String facilityId) async {
    final data = (await _api.get(
      '/owner/parking-lots/$facilityId/gates',
    ))['data'];
    return [
      if (data is List)
        for (final item in data)
          if (item is Map)
            FacilityGate.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// Adds a gate; with [photo] it is sent as multipart in the same
  /// request, its stamp as `photo_latitude` and so on.
  Future<FacilityGate> addGate(
    String facilityId, {
    required String name,
    required GateType type,
    required double latitude,
    required double longitude,
    LocatedPhoto? photo,
  }) async {
    final path = '/owner/parking-lots/$facilityId/gates';
    final fields = {
      'name': name,
      'type': type.wire,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
    };
    return FacilityGate.fromJson(
      ApiClient.object(
        photo == null
            ? await _api.post(
                path,
                body: {
                  'name': name,
                  'type': type.wire,
                  'latitude': latitude,
                  'longitude': longitude,
                },
              )
            : await _api.upload(
                path,
                field: 'photo',
                file: photo.file,
                fields: {
                  ...fields,
                  ...photo.fields(prefix: 'photo_'),
                },
              ),
      ),
    );
  }

  Future<FacilityGate> updateGate(
    String facilityId,
    String gateId, {
    String? name,
    GateType? type,
    double? latitude,
    double? longitude,
  }) async => FacilityGate.fromJson(
    ApiClient.object(
      await _api.patch(
        '/owner/parking-lots/$facilityId/gates/$gateId',
        body: {
          'name': ?name,
          'type': ?type?.wire,
          'latitude': ?latitude,
          'longitude': ?longitude,
        },
      ),
    ),
  );

  /// Refused with PARKING_LOT_INCOMPLETE for the last gate of an approved
  /// facility.
  Future<void> deleteGate(String facilityId, String gateId) =>
      _api.delete('/owner/parking-lots/$facilityId/gates/$gateId');

  Future<FacilityGate> setGatePhoto(
    String facilityId,
    String gateId,
    LocatedPhoto photo,
  ) async => FacilityGate.fromJson(
    ApiClient.object(
      await _api.upload(
        '/owner/parking-lots/$facilityId/gates/$gateId/photo',
        field: 'photo',
        file: photo.file,
        fields: photo.fields(),
      ),
    ),
  );

  Future<void> removeGatePhoto(String facilityId, String gateId) =>
      _api.delete('/owner/parking-lots/$facilityId/gates/$gateId/photo');

  // Amenity photos ----------------------------------------------------------

  String _amenityPhotos(String facilityId, String code) =>
      '/owner/parking-lots/$facilityId/amenities/$code/photos';

  Future<List<ParkingPhoto>> amenityPhotos(
    String facilityId,
    String code,
  ) async {
    final data = (await _api.get(_amenityPhotos(facilityId, code)))['data'];
    return [
      if (data is List)
        for (final item in data)
          if (item is Map)
            ParkingPhoto.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// Refused with VALIDATION_FAILED over the maximum, or when the facility
  /// does not offer the amenity.
  Future<ParkingPhoto> addAmenityPhoto(
    String facilityId,
    String code,
    LocatedPhoto photo,
  ) async => ParkingPhoto.fromJson(
    ApiClient.object(
      await _api.upload(
        _amenityPhotos(facilityId, code),
        field: 'photo',
        file: photo.file,
        fields: photo.fields(),
      ),
    ),
  );

  Future<void> deleteAmenityPhoto(
    String facilityId,
    String code,
    String photoId,
  ) => _api.delete('${_amenityPhotos(facilityId, code)}/$photoId');

  /// Replaces the opening hours. All seven days are sent.
  Future<void> setHours(String id, List<OperatingHourInput> hours) => _api.put(
    '/owner/parking-lots/$id/operating-hours',
    body: {
      'hours': [for (final day in hours) day.toJson()],
    },
  );

  Future<void> submitFacility(String id) => _api.post(
    '/owner/parking-lots/$id/submit',
    body: const <String, Object?>{},
  );

  /// [largestVehicleSize] is for car pools only; the API refuses it on
  /// another pool.
  Future<InventoryPool> createPool(
    String facilityId, {
    required String vehicleType,
    required int capacity,
    VehicleSize? largestVehicleSize,
  }) async => InventoryPool.fromJson(
    ApiClient.object(
      await _api.post(
        '/owner/parking-lots/$facilityId/pools',
        body: {
          'vehicle_type': vehicleType,
          'capacity': capacity,
          'largest_vehicle_size': ?largestVehicleSize?.wire,
        },
      ),
    ),
  );

  /// The largest car a car pool takes.
  Future<void> setPoolLargestVehicleSize(String poolId, VehicleSize size) =>
      _api.patch(
        '/owner/pools/$poolId',
        body: {'largest_vehicle_size': size.wire},
      );

  /// A pool's numbered bays, active and inactive, in label order.
  Future<List<ParkingSpace>> spaces(String poolId) async =>
      _spaceList(await _api.get('/owner/pools/$poolId/spaces'));

  /// Switches between any free space and numbered bays. Switching to
  /// numbered needs the first bays' [labels].
  Future<void> setAllocationMode(
    String poolId,
    AllocationMode mode, {
    List<String> labels = const [],
  }) => _api.put(
    '/owner/pools/$poolId/allocation-mode',
    body: {
      'allocation_mode': mode.wire,
      if (labels.isNotEmpty) 'labels': labels,
    },
  );

  /// Adds bays and returns all of the pool's bays.
  Future<List<ParkingSpace>> addSpaces(
    String poolId,
    List<String> labels,
  ) async => _spaceList(
    await _api.post('/owner/pools/$poolId/spaces', body: {'labels': labels}),
  );

  Future<void> setSpaceActive(String poolId, String spaceId, bool isActive) =>
      _api.patch(
        '/owner/pools/$poolId/spaces/$spaceId',
        body: {'is_active': isActive},
      );

  /// What the bay offers (accessible, ev, covered); replaces the list.
  Future<void> setSpaceFeatures(
    String poolId,
    String spaceId,
    List<String> features,
  ) => _api.patch(
    '/owner/pools/$poolId/spaces/$spaceId',
    body: {'features': features},
  );

  /// Only a bay that was never booked can be deleted.
  Future<void> deleteSpace(String poolId, String spaceId) =>
      _api.delete('/owner/pools/$poolId/spaces/$spaceId');

  static List<ParkingSpace> _spaceList(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map) ParkingSpace.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  Future<void> updatePoolCapacity(String poolId, int capacity) =>
      _api.patch('/owner/pools/$poolId', body: {'capacity': capacity});

  /// Sets what one hour or one day costs. The amount is sent as a decimal
  /// string, like every amount.
  Future<void> setRate(String poolId, RateType type, Decimal amount) =>
      _api.put(
        '/owner/pools/$poolId/rates/${type.wire}',
        body: {'amount': amount.toStringAsFixed(2)},
      );

  /// Stops offering a rate. The API keeps it as history, and refuses to
  /// end the last rate of an active pool (`RATE_REQUIRED`).
  Future<void> endRate(String poolId, RateType type) =>
      _api.delete('/owner/pools/$poolId/rates/${type.wire}');
}

/// What the identity service needs from the owner's cards.
class IdentityRequirements {
  const IdentityRequirements({
    this.panNeedsDateOfBirth = false,
    this.panAsksNameOnPan = false,
  });

  /// The PAN check matches the date of birth printed on the PAN.
  final bool panNeedsDateOfBirth;

  /// The PAN check matches the name as printed on the PAN (never stored).
  final bool panAsksNameOnPan;
}
