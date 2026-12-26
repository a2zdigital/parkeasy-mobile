import 'package:app/core/api/api_client.dart';
import 'package:app/core/auth/token_store.dart';
import 'package:app/core/files/located_photo.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/maps/directions.dart';
import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/maps/marker_map.dart';
import 'package:app/core/maps/route_map.dart';
import 'package:app/core/platform/app_exit.dart';
import 'package:app/core/platform/external_link_opener.dart';
import 'package:app/core/platform/secure_screen.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/push/push_messaging.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/scanning/qr_scanner.dart';
import 'package:app/features/gate/data/gate_preferences.dart';
import 'package:app/features/owner/state/aadhaar_digilocker_notifier.dart';
import 'package:app/features/search/state/map_search_notifier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fakes.dart';

/// The app's dependencies with every edge faked: HTTP, token storage and
/// the clock.
class Harness {
  Harness({StoredToken? token, DateTime? now})
    : http = FakeHttpAdapter(),
      tokens = InMemoryTokenStore(token),
      files = FakeFilePicker(),
      location = FakeLocationService(),
      push = FakePushMessaging(),
      scanner = FakeQrScanner(),
      secureScreen = FakeSecureScreen(),
      links = FakeLinkOpener(),
      now = now ?? DateTime.utc(2026, 11, 2, 4) {
    // Explore loads as soon as the user is in; by default it finds nothing.
    http.stubs['/parking-lots'] = searchJson(const []);
    // The Activity badge asks for this whenever the customer area is shown.
    http.stubs['/notifications/unread-count'] = unreadJson(0);
    // The owner application screen lists its documents; none by default.
    http.stubs['/owner/application/documents'] = {'data': <Object?>[]};
    // The application checklist reads the bank account; none by default.
    http.stubs['/owner/bank-account'] = {'data': null};
    // Withdraw reads the UPI ID too; none by default.
    http.stubs['/owner/upi-id'] = {'data': null};
    // Not signed in as a gate guard, and no guards, unless a test says so.
    http.stubs['/gate/me'] = {'data': null};
    http.stubs['/owner/guards'] = {'data': <Object?>[]};
    // GST is optional; none by default.
    http.stubs['/owner/gst-registrations'] = {'data': <Object?>[]};
    // Addresses: the state list, and one PIN code that is known.
    http.stubs['/places/states'] = {
      'data': ['Karnataka', 'Kerala', 'Tamil Nadu'],
    };
    http.stubs['/places/pincodes/560001'] = {
      'data': {
        'pincode': '560001',
        'state': 'Karnataka',
        'district': 'Bengaluru',
        'cities': ['Bengaluru', 'Bangalore GPO', 'Shivajinagar'],
      },
    };
    // Booking review lists the customer's vehicles; none by default.
    http.stubs['/vehicles'] = {'data': <Object?>[]};
    // Whether the person is a gate attendant is asked at sign-in; most
    // people are not.
    http.stubs['/gate/facilities'] = {'data': <Object?>[]};
  }

  final FakeHttpAdapter http;
  final InMemoryTokenStore tokens;
  final FakeFilePicker files;

  /// The camera for facility, gate and amenity photos.
  final FakeCameraService camera = FakeCameraService();
  final FakeLocationService location;
  final FakePushMessaging push;
  final FakeQrScanner scanner;
  final FakeSecureScreen secureScreen;
  final FakeLinkOpener links;

  /// What gate mode remembers on the phone (customer app chosen,
  /// facility chosen).
  final InMemoryGatePreferencesStore gatePreferences =
      InMemoryGatePreferencesStore();

  final FakeMapView maps = FakeMapView();
  final FakeRouteMapView routeMap = FakeRouteMapView();
  final FakeDirections directions = FakeDirections();

  /// How many times the app asked to close itself (double back).
  int exits = 0;
  final FakeMarkerMapView markerMap = FakeMarkerMapView();

  /// Whether this build has a Google Maps key. Set before the app starts.
  bool mapsAvailable = true;

  /// Explore opens on the map in the app. Most tests are about the list,
  /// so they start there; a test of the map sets this before the app
  /// starts.
  bool exploreOnMap = false;

  /// The plate camera. None by default, as in the app today; set it before
  /// the app starts to offer "Scan number plate".
  FakePlateReader? plates;

  /// How many times the DigiLocker check waited between two questions.
  int digilockerWaits = 0;

  /// The waits before a request was sent again, such as the one retry
  /// after `PROVIDER_CHECK_IN_PROGRESS`. Never in real time.
  final List<Duration> retryWaits = [];
  DateTime now;

  late final List<Override> overrides = [
    appConfigProvider.overrideWithValue(testConfig),
    tokenStoreProvider.overrideWithValue(tokens),
    gatePreferencesStoreProvider.overrideWithValue(gatePreferences),
    clockProvider.overrideWithValue(() => now),
    filePickerServiceProvider.overrideWithValue(files),
    cameraServiceProvider.overrideWithValue(camera),
    locationServiceProvider.overrideWithValue(location),
    pushMessagingProvider.overrideWithValue(push),
    qrScannerProvider.overrideWithValue(scanner),
    // Never the real camera in a test: no reader unless the test gives one.
    plateReaderProvider.overrideWithValue(plates),
    secureScreenProvider.overrideWithValue(secureScreen),
    externalLinkOpenerProvider.overrideWithValue(links),
    // The DigiLocker check never waits in real time.
    digilockerPollDelayProvider.overrideWithValue(
      (_) async => digilockerWaits++,
    ),
    retryDelayProvider.overrideWithValue(
      (delay) async => retryWaits.add(delay),
    ),
    // Never reach the OpenStreetMap tile servers from tests.
    // The map is drawn by a stand-in; a key is "configured" unless a test
    // says otherwise.
    mapViewProvider.overrideWithValue(maps),
    markerMapViewProvider.overrideWithValue(markerMap),
    routeMapViewProvider.overrideWithValue(routeMap),
    directionsLauncherProvider.overrideWithValue(directions),
    appExitProvider.overrideWithValue(() => exits++),
    exploreOnMapProvider.overrideWith((ref) => exploreOnMap),
    // The map searches as soon as it stops, without the pause.
    mapSearchDebounceProvider.overrideWithValue(Duration.zero),
    mapsAvailableProvider.overrideWith((ref) async => mapsAvailable),
    apiClientProvider.overrideWith(
      (ref) => ApiClient(
        dio: Dio()..httpClientAdapter = http,
        tokenStore: tokens,
        authEvents: ref.watch(authEventsProvider),
        config: testConfig,
        platform: 'android',
        clock: () => now,
      ),
    ),
  ];

  ProviderContainer container() => ProviderContainer(overrides: overrides);
}

Map<String, dynamic> userJson({
  String? name = 'Asha',
  String? email,
  bool complete = true,
  List<String> roles = const ['customer'],
}) => {
  'id': '01M4JQSZSNAVTVCMS8A7AJ0USR',
  'name': name,
  'phone': '+919000000001',
  'email': email,
  'status': 'active',
  'roles': roles,
  'is_profile_complete': complete,
  'created_at': '2026-10-10T10:00:00Z',
};

Map<String, dynamic> sessionJson({bool newUser = false}) => {
  'data': {
    'token': '12|secret',
    'token_type': 'Bearer',
    'expires_at': '2027-01-08T10:00:00Z',
    'is_new_user': newUser,
    'user': userJson(name: newUser ? null : 'Asha', complete: !newUser),
  },
};

const errorUnauthenticated = {
  'error': {'code': 'UNAUTHENTICATED', 'message': 'Sign in.'},
};

Map<String, dynamic> summaryJson({
  String id = '01M4JQSZSNAVTVCMS8A7AJ0WJ9',
  String name = 'MG Road Metro Parking',
  double distanceKm = 0.42,
  String bookingMode = 'instant',
  String? hourly = '40.00',
  List<String> vehicles = const ['car'],
}) => {
  'id': id,
  'name': name,
  'address_line': '12 MG Road',
  'city': 'Bengaluru',
  'latitude': 12.9756,
  'longitude': 77.605,
  'distance_km': distanceKm,
  'booking_mode': bookingMode,
  'accepts_online_payment': true,
  'accepts_onsite_payment': true,
  'amenities': ['cctv'],
  'amenity_details': [
    {'code': 'cctv', 'name': 'CCTV'},
  ],
  'pools': [
    for (final code in vehicles)
      {
        'vehicle_type': {
          'code': code,
          'name': code == 'car' ? 'Car' : 'Two wheeler',
        },
        'hourly_rate': hourly,
        'daily_rate': null,
      },
  ],
  'from_hourly_rate': hourly,
  'currency': 'INR',
};

Map<String, dynamic> searchJson(
  List<Map<String, dynamic>> items, {
  int page = 1,
  int lastPage = 1,
}) => {
  'data': items,
  'meta': {
    'page': page,
    'per_page': 20,
    'total': items.length,
    'last_page': lastPage,
  },
};

Map<String, dynamic> lotJson({String timezone = 'Asia/Kolkata'}) => {
  'data': {
    'id': '01M4JQSZSNAVTVCMS8A7AJ0WJ9',
    'name': 'MG Road Metro Parking',
    'description': 'Secure parking beside the metro.',
    'address_line': '12 MG Road',
    'city': 'Bengaluru',
    'state': 'Karnataka',
    'postal_code': '560001',
    'latitude': 12.9756,
    'longitude': 77.605,
    'timezone': timezone,
    'booking_mode': 'owner_approval',
    'accepts_online_payment': true,
    'accepts_onsite_payment': false,
    'amenities': [
      {'code': 'cctv', 'name': 'CCTV'},
    ],
    'operating_hours': [
      {
        'day_of_week': 1,
        'is_closed': false,
        'opens_at': '00:00',
        'closes_at': '24:00',
      },
      {
        'day_of_week': 2,
        'is_closed': false,
        'opens_at': '06:00',
        'closes_at': '22:30',
      },
      {
        'day_of_week': 7,
        'is_closed': true,
        'opens_at': null,
        'closes_at': null,
      },
    ],
    'pools': [
      {
        'id': '01M4JQSZT0000000000000POOL',
        'vehicle_type': {'code': 'car', 'name': 'Car'},
        'allocation_mode': 'pooled',
        'capacity': 40,
        'is_active': true,
        'rates': [
          {'rate_type': 'hourly', 'amount': '40.00', 'currency': 'INR'},
          {'rate_type': 'daily', 'amount': '250.00', 'currency': 'INR'},
        ],
      },
      {
        'id': '01M4JQSZT000000000000POOL2',
        'vehicle_type': {'code': 'two_wheeler', 'name': 'Two wheeler'},
        'allocation_mode': 'pooled',
        'capacity': 1,
        'is_active': true,
        'rates': [
          {'rate_type': 'hourly', 'amount': '15.00', 'currency': 'INR'},
        ],
      },
    ],
  },
};

Map<String, dynamic> quoteJson({String total = '80.00', int hours = 2}) => {
  'data': {
    'parking_lot_id': '01M4JQSZSNAVTVCMS8A7AJ0WJ9',
    'vehicle_type': 'car',
    'start_at': '2026-11-02T04:30:00Z',
    'end_at': '2026-11-02T06:30:00Z',
    'timezone': 'Asia/Kolkata',
    'booking_mode': 'owner_approval',
    'accepts_online_payment': true,
    'accepts_onsite_payment': false,
    'lines': [
      {
        'rate_type': 'hourly',
        'quantity': hours,
        'unit_amount': '40.00',
        'amount': total,
      },
    ],
    'base_amount': total,
    'total_amount': total,
    'currency': 'INR',
    'free_cancellation_minutes': 60,
    'free_cancellation_until': '2026-11-02T03:30:00Z',
  },
};

Map<String, dynamic> availabilityJson({int left = 12}) => {
  'data': {
    'parking_lot_id': '01M4JQSZSNAVTVCMS8A7AJ0WJ9',
    'vehicle_type': 'car',
    'start_at': '2026-11-02T04:30:00Z',
    'end_at': '2026-11-02T06:30:00Z',
    'capacity': 40,
    'spaces_left': left,
    'is_within_operating_hours': true,
    'is_available': left > 0,
  },
};

const bookingId = '01M4JQYWW2WEFYAASEC49S6PW3';

Map<String, dynamic> bookingJson({
  String id = bookingId,
  String status = 'confirmed',
  String paymentMode = 'on_site',
  String? bookingMode,
  String reference = 'BK-K2M5XCN4',
  bool? refundEligible,
  String? approvalDeadline,
  String? paymentDeadline,
  String? checkedInAt,
  bool? refundIfCancelledNow,
  int? myRating,
  String? spaceLabel,
  String? checkInCode,
  String? checkOutCode,
  String? checkedOutAt,
  String? bookingPaymentStatus,
  String? freeTimeUntil,
  String? overstayTotal,
  String startAt = '2026-11-02T04:30:00Z',
  String endAt = '2026-11-02T06:30:00Z',
}) => {
  'id': id,
  'reference': reference,
  'status': status,
  'booking_mode':
      bookingMode ??
      (status == 'pending_approval' ? 'owner_approval' : 'instant'),
  'payment_mode': paymentMode,
  'payment_required': status == 'awaiting_payment',
  'parking_lot': {
    'id': '01M4JQSZSNAVTVCMS8A7AJ0WJ9',
    'name': 'MG Road Metro Parking',
  },
  'vehicle_type': 'car',
  'space_label': spaceLabel,
  'check_in_code': checkInCode,
  'check_out_code': checkOutCode,
  'booking_payment_status': ?bookingPaymentStatus,
  'free_time_until': ?freeTimeUntil,
  if (overstayTotal != null)
    'overstay': {
      'minutes': 40,
      'parking_amount': overstayTotal,
      'gst_amount': '0.00',
      'total_amount': overstayTotal,
    },
  'start_at': startAt,
  'end_at': endAt,
  'timezone': 'Asia/Kolkata',
  'price_lines': [
    {
      'rate_type': 'hourly',
      'quantity': 2,
      'unit_amount': '40.00',
      'amount': '80.00',
    },
  ],
  'base_amount': '80.00',
  'total_amount': '80.00',
  'currency': 'INR',
  'approval_deadline_at': approvalDeadline,
  'payment_deadline_at': paymentDeadline,
  'confirmed_at': status == 'confirmed' ? '2026-11-02T04:18:00Z' : null,
  'checked_in_at': checkedInAt,
  'checked_out_at': checkedOutAt,
  'cancelled_at': status == 'cancelled' ? '2026-11-02T04:20:00Z' : null,
  'cancellation_reason': null,
  'refund_eligible': refundEligible,
  'free_cancellation_until': '2026-11-02T03:30:00Z',
  'refund_if_cancelled_now': refundIfCancelledNow,
  'my_rating': myRating,
  'created_at': '2026-11-02T04:18:00Z',
};

Map<String, dynamic> bookingsJson(
  List<Map<String, dynamic>> items, {
  String? nextCursor,
}) => {
  'data': items,
  'meta': {
    'per_page': 20,
    'next_cursor': nextCursor,
    'has_more': nextCursor != null,
  },
};

Map<String, dynamic> orderJson({
  String status = 'created',
  String provider = 'cashfree',
  bool payable = true,
}) => {
  'id': '01M4JQSZSNAVTVCMS8A7AJ0ORD',
  'booking_id': bookingId,
  'status': status,
  'amount': '80.00',
  'currency': 'INR',
  'provider': provider,
  'checkout': !payable
      ? null
      : {
          'provider': provider,
          'order_id': 'order_abc',
          if (provider == 'cashfree') ...{
            'payment_session_id': 'session_test_abc',
            'environment': 'sandbox',
          } else if (provider == 'razorpay') ...{
            'key_id': 'rzp_test_public',
            'amount_minor': 8000,
            'currency': 'INR',
            'name': 'Parking Co',
            'description': 'Booking BK-K2M5XCN4',
          } else ...{
            'amount_minor': 8000,
            'currency': 'INR',
          },
        },
  'expires_at': '2026-11-02T04:28:00Z',
  'paid_at': status == 'succeeded' ? '2026-11-02T04:19:00Z' : null,
};

Map<String, dynamic> paymentJson({
  String orderStatus = 'pending',
  String bookingStatus = 'awaiting_payment',
  String provider = 'cashfree',
}) => {
  'data': {
    'payment_mode': 'online',
    'booking_status': bookingStatus,
    'payment_required': bookingStatus == 'awaiting_payment',
    'order': orderJson(
      status: orderStatus,
      provider: provider,
      payable: orderStatus == 'created' || orderStatus == 'pending',
    ),
  },
};

Map<String, dynamic> unreadJson(int count) => {
  'data': {'unread_count': count},
};

Map<String, dynamic> notificationJson({
  String id = 'n1',
  String type = 'booking.confirmed',
  String title = 'Booking confirmed',
  bool read = false,
  String? forBooking = bookingId,
  String? audience,
}) => {
  'id': id,
  'type': type,
  'title': title,
  'body': 'Your booking BK-K2M5XCN4 is confirmed.',
  'payload': forBooking == null
      ? <Object?>[]
      : {'booking_id': forBooking, 'audience': ?audience},
  'is_read': read,
  'read_at': read ? '2026-11-02T04:20:00Z' : null,
  'created_at': '2026-11-02T04:18:00Z',
};

/// A cursor-paged list of anything.
Map<String, dynamic> pageJson(List<Object?> items, {String? nextCursor}) => {
  'data': items,
  'meta': {
    'per_page': 20,
    'next_cursor': nextCursor,
    'has_more': nextCursor != null,
  },
};

Map<String, dynamic> ownerJson({String status = 'approved', String? reason}) =>
    {
      'data': {
        'id': '01M4JQSZSNAVTVCMS8A7AJ0OWN',
        'business_name': 'Ravi Parking Services',
        'contact_phone': '+919000000002',
        'verification_status': status,
        'rejection_reason': reason,
        'verified_at': status == 'approved' ? '2026-10-10T10:00:00Z' : null,
        'created_at': '2026-10-09T10:00:00Z',
      },
    };

Map<String, dynamic> collectionJson({bool collected = false}) => {
  'data': {
    'payment_mode': 'on_site',
    'amount_due': '80.00',
    'currency': 'INR',
    'collection': collected
        ? {
            'id': 'c1',
            'booking_id': bookingId,
            'amount': '80.00',
            'currency': 'INR',
            'collected_at': '2026-11-02T04:40:00Z',
          }
        : null,
  },
};

Map<String, dynamic> earningsJson() => {
  'data': {
    'currency': 'INR',
    'payable_balance': '136.00',
    'commission_owed': '18.00',
    'online': {
      'collected': '160.00',
      'commission': '24.00',
      'earned': '136.00',
      'refunded': '0.00',
    },
    'on_site': {'collected': '120.00', 'commission': '18.00'},
  },
};

const facilityId = '01M4JQSZSNAVTVCMS8A7AJ0WJ9';

/// A facility as its owner sees it. By default a fresh draft with nothing
/// set up.
Map<String, dynamic> facilityJson({
  String status = 'draft',
  bool withPool = false,
  bool withHours = false,
  String? reason,
  bool paused = false,
}) {
  final lot = Map<String, dynamic>.from(
    lotJson()['data']! as Map<String, dynamic>,
  );
  final pools = lot['pools']! as List<Object?>;
  final hours = [
    for (var day = 1; day <= 7; day++)
      {
        'day_of_week': day,
        'is_closed': false,
        'opens_at': '00:00',
        'closes_at': '24:00',
      },
  ];
  return {
    'data': {
      ...lot,
      'booking_mode': 'instant',
      'accepts_onsite_payment': true,
      'pools': withPool ? [pools.first] : <Object?>[],
      'operating_hours': withHours ? hours : <Object?>[],
      'approval_status': status,
      'rejection_reason': reason,
      'is_active': status == 'approved',
      'is_paused': paused,
      'submitted_at': null,
      'reviewed_at': null,
      'created_at': '2026-10-08T08:00:00Z',
      'updated_at': '2026-10-09T08:00:00Z',
    },
  };
}

Map<String, dynamic> optionsJson() => {
  'data': {
    'default_booking_mode': 'instant',
    'selectable_booking_modes': ['instant', 'owner_approval'],
    'rate_types': ['hourly', 'daily'],
    'vehicle_types': [
      {'code': 'car', 'name': 'Car'},
      {'code': 'two_wheeler', 'name': 'Two wheeler'},
    ],
    'amenities': [
      {'code': 'cctv', 'name': 'CCTV'},
      {'code': 'covered', 'name': 'Covered'},
    ],
    'default_timezone': 'Asia/Kolkata',
    'currency': 'INR',
  },
};

const vehicleId = '01M4JQZ0VEH1C1E000000000V1';

/// A customer's vehicle as the API sends it.
Map<String, dynamic> vehicleJson({
  String id = vehicleId,
  String number = 'KA 01 AB 1234',
  String? nickname,
  bool isDefault = true,
  String? sizeClass = 'compact',
  String sizeSource = 'rc',
  String? vehicleType = 'car',
  bool rcVerified = true,
  bool blocked = false,
  String? relationship = 'owner',
  bool ownerNameMatched = true,
  bool relationshipRequired = false,
  String linkStatus = 'active',
  bool canReportMisuse = false,
  Map<String, Object?>? ownerCheck,
}) => {
  'id': id,
  'owner_check': ownerCheck,
  'rc_verified': rcVerified,
  'blocked': blocked,
  'relationship': relationship,
  'owner_name_matched': ownerNameMatched,
  'relationship_required': relationshipRequired,
  'link_status': linkStatus,
  'can_report_misuse': canReportMisuse,
  'registration_number': number,
  'nickname': nickname,
  'is_default': isDefault,
  'size_class': sizeClass,
  'size_label': 'Compact',
  'size_source': sizeSource,
  'vehicle_type': vehicleType,
  'maker': 'Maruti',
  'model': 'Swift',
  'colour': 'White',
  'fuel': 'Petrol',
  'seat_capacity': 5,
  'rc_valid_until': '2035-03-31',
  'verified_at': '2026-11-01T10:00:00Z',
  'created_at': '2026-11-01T10:00:00Z',
};

Map<String, dynamic> apiError(String code, {Map<String, Object?>? details}) => {
  'error': {'code': code, 'message': 'Refused.', 'details': ?details},
};

/// One facility on the Explore map, as `GET /parking-lots/map` sends it.
Map<String, dynamic> markerJson({
  String id = '01M4JQSZSNAVTVCMS8A7AJ0WJ9',
  String name = 'MG Road Metro Parking',
  String? rate = '40.00',
  String availability = 'available',
  int? spacesLeft,
  String? rating = '4.3',
  int ratingCount = 12,
}) => {
  'id': id,
  'name': name,
  'latitude': 12.9756,
  'longitude': 77.6067,
  'from_hourly_rate': rate,
  'currency': 'INR',
  'availability': availability,
  'spaces_left': spacesLeft,
  'rating': rating,
  'rating_count': ratingCount,
  'accepts_online_payment': true,
};

Map<String, dynamic> mapJson(
  List<Map<String, dynamic>> markers, {
  bool truncated = false,
}) => {
  'data': markers,
  'meta': {'count': markers.length, 'truncated': truncated, 'max_markers': 200},
};

const walkInId = '01M4JQZ0WALK1N000000000W01';

/// A walk-in parked at the gate, as the API sends it: no customer, paid at
/// the facility, amounts zero until it leaves.
Map<String, dynamic> walkInJson({
  String id = walkInId,
  String status = 'parked',
  String plate = 'KA01AB1234',
  String? note = 'Keys with the attendant',
  String checkedInAt = '2026-11-02T03:15:00Z',
  String? checkedOutAt,
  String total = '0.00',
}) {
  final booking = bookingJson(
    id: id,
    status: status,
    reference: 'WI-${plate.substring(plate.length - 4)}',
    checkedInAt: checkedInAt,
    checkedOutAt: checkedOutAt,
    startAt: checkedInAt,
  );
  return {
    ...booking,
    'source': 'walk_in',
    'payment_mode': 'on_site',
    'walk_in_note': note,
    'customer': null,
    'vehicle': {'registration_number': plate},
    'base_amount': total,
    'total_amount': total,
    'price_lines': <Object?>[],
  };
}
