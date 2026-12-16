import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:app/core/auth/token_store.dart';
import 'package:app/core/config/app_config.dart';
import 'package:app/core/files/located_photo.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/maps/directions.dart';
import 'package:app/core/maps/location_picker.dart';
import 'package:app/core/maps/marker_map.dart';
import 'package:app/core/maps/route_map.dart';
import 'package:app/core/payment/checkout_launcher.dart';
import 'package:app/core/platform/external_link_opener.dart';
import 'package:app/core/platform/secure_screen.dart';
import 'package:app/core/push/push_messaging.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/scanning/qr_scanner.dart';
import 'package:app/features/gate/data/gate_preferences.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

final testConfig = AppConfig.validated(
  apiBaseUrl: 'http://api.test',
  environment: 'local',
  enablePaymentSimulation: true,
  appVersion: '1.2.3',
  searchLatitude: '12.9716',
  searchLongitude: '77.5946',
  searchLabel: 'Bengaluru',
  searchRadiusKm: '25',
);

class InMemoryTokenStore implements TokenStore {
  InMemoryTokenStore([this.token]);

  StoredToken? token;
  String? registrationIntent;

  @override
  Future<StoredToken?> read() async => token;

  @override
  Future<void> write(StoredToken token) async => this.token = token;

  @override
  Future<String?> readRegistrationIntent() async => registrationIntent;

  @override
  Future<void> writeRegistrationIntent(String intent) async =>
      registrationIntent = intent;

  @override
  Future<void> clearRegistrationIntent() async => registrationIntent = null;

  @override
  Future<void> clear() async {
    token = null;
    registrationIntent = null;
  }
}

StoredToken validToken([String value = 'token-1']) =>
    StoredToken(value: value, expiresAt: DateTime.utc(2099));

/// Answers HTTP requests from a queue and records what was sent, so tests
/// never reach a network.
class FakeHttpAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final List<Object> _answers = [];

  /// Standing answers by path, used for every GET of that path. They
  /// take precedence over the queue, so background loads (the Explore
  /// list) do not consume answers meant for the step under test.
  final Map<String, Object?> stubs = {};

  int _inFlight = 0;

  /// Completes when no request is in flight and none has started for a
  /// few consecutive checks: the code under test has finished reacting.
  /// Waits for the work itself, not for a fixed time, so it is as fast as
  /// the machine and never too short on a slow one.
  Future<void> idle() async {
    var quiet = 0;
    var seen = requests.length;
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (quiet < 4 && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (_inFlight == 0 && requests.length == seen) {
        quiet++;
      } else {
        quiet = 0;
        seen = requests.length;
      }
    }
  }

  Future<void> waitForRequests(int count) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (requests.length < count && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    if (requests.length < count) {
      throw StateError(
        'Expected $count HTTP requests; got ${requests.length}.',
      );
    }
  }

  void respond(int status, Object? body, {Map<String, String>? headers}) {
    _answers.add(
      ResponseBody.fromString(
        body is String ? body : jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [
            body is String ? 'text/html' : Headers.jsonContentType,
          ],
          for (final entry in (headers ?? const <String, String>{}).entries)
            entry.key: [entry.value],
        },
      ),
    );
  }

  void respondLater(
    int status,
    Object? body, {
    required Completer<void> release,
    Map<String, String>? headers,
  }) {
    _answers.add(
      _DeferredAnswer(
        ResponseBody.fromString(
          body is String ? body : jsonEncode(body),
          status,
          headers: {
            Headers.contentTypeHeader: [
              body is String ? 'text/html' : Headers.jsonContentType,
            ],
            for (final entry in (headers ?? const <String, String>{}).entries)
              entry.key: [entry.value],
          },
        ),
        release.future,
      ),
    );
  }

  void fail(DioExceptionType type) => _answers.add(type);

  /// Answers kept for one path, used before the shared queue: for requests
  /// that happen in the background, such as the support contact.
  final Map<String, List<Object>> _byPath = {};

  void respondTo(String path, int status, Object? body) =>
      (_byPath[path] ??= []).add(
        ResponseBody.fromString(
          jsonEncode(body),
          status,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );

  void failFor(String path, DioExceptionType type) =>
      (_byPath[path] ??= []).add(type);

  RequestOptions get last => requests.last;

  Object? get lastBody {
    final data = last.data;
    return data is String ? jsonDecode(data) : data;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    _inFlight++;
    try {
      return await _answer(options);
    } finally {
      _inFlight--;
    }
  }

  /// The bookings the active-booking card on Explore finds, by API status.
  /// Its requests (a small `per_page`) never take an answer queued or
  /// stubbed for the Bookings tab.
  List<Map<String, dynamic>> activeBookings = [];

  Future<ResponseBody> _answer(RequestOptions options) async {
    if (options.method == 'GET' &&
        options.path == '/bookings' &&
        options.queryParameters.containsKey('per_page')) {
      final status = options.queryParameters['filter[status]'];
      return ResponseBody.fromString(
        jsonEncode({
          'data': [
            for (final booking in activeBookings)
              if (booking['status'] == status) booking,
          ],
          'meta': {'per_page': 10, 'next_cursor': null, 'has_more': false},
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    final forPath = _byPath[options.path];
    if (forPath != null && forPath.isNotEmpty) {
      final answer = forPath.removeAt(0);
      if (answer is DioExceptionType) {
        throw DioException(requestOptions: options, type: answer);
      }
      return answer as ResponseBody;
    }
    if (options.method == 'GET' && stubs.containsKey(options.path)) {
      return ResponseBody.fromString(
        jsonEncode(stubs[options.path]),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    // A gate pass nobody stubbed: the API has none, and the app falls back
    // to the plain code. Never takes an answer queued for something else.
    if (options.method == 'GET' &&
        (options.path.endsWith('/check-in-pass') ||
            options.path.endsWith('/check-out-pass'))) {
      return ResponseBody.fromString(
        jsonEncode({
          'error': {'code': 'NOT_FOUND', 'message': 'Not found.'},
        }),
        404,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    // Background lists nobody stubbed are empty, never taking an answer
    // queued for the step under test: the gate facilities on Profile and a
    // facility's attendants.
    if (options.method == 'GET' &&
        (options.path == '/gate/facilities' ||
            options.path.endsWith('/attendants') ||
            options.path.endsWith('/gates') ||
            options.path.endsWith('/walk-ins') ||
            RegExp(r'/amenities/[^/]+/photos$').hasMatch(options.path) ||
            options.path == '/owner/gst-registrations' ||
            options.path == '/owner/application/documents')) {
      return ResponseBody.fromString(
        jsonEncode({'data': <Object>[]}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    // How full a live facility is, shown beside its walk-ins: nothing
    // parked and no spaces unless a test stubs it.
    if (options.method == 'GET' && options.path.endsWith('/occupancy')) {
      return ResponseBody.fromString(
        jsonEncode(occupancyJson()),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    // What an applicant left on file, read to fill the owner-details form:
    // nothing unless a test stubs it.
    if (options.method == 'GET' &&
        (options.path == '/owner/bank-account' ||
            options.path == '/owner/upi-id')) {
      return ResponseBody.fromString(
        jsonEncode({'data': null}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (options.method == 'GET' &&
        (options.path == '/gate/facilities' ||
            options.path.endsWith('/attendants'))) {
      return ResponseBody.fromString(
        jsonEncode({'data': <Object>[]}),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    // The support contact and legal links, asked for by Help and the
    // close-account sheet: unknown unless a test stubs it or answers it with
    // respondTo, never taking an answer queued for something else.
    if (options.method == 'GET' && options.path == '/app/info') {
      return ResponseBody.fromString(
        jsonEncode({
          'error': {'code': 'NOT_FOUND', 'message': 'Not found.'},
        }),
        404,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    if (_answers.isEmpty) {
      throw StateError('No fake answer queued for ${options.path}.');
    }
    final answer = _answers.removeAt(0);
    if (answer is _DeferredAnswer) {
      await answer.release;
      return answer.response;
    }
    if (answer is DioExceptionType) {
      throw DioException(requestOptions: options, type: answer);
    }
    return answer as ResponseBody;
  }

  @override
  void close({bool force = false}) {}
}

class _DeferredAnswer {
  const _DeferredAnswer(this.response, this.release);

  final ResponseBody response;
  final Future<void> release;
}

/// Stands in for the system file picker: hands back [next] (null = the
/// user cancelled) and records the extensions it was asked for.
class FakeFilePicker implements FilePickerService {
  PickedFile? next;

  /// Set to make the next pick fail the way the platform picker can.
  PickProblem? problem;
  final List<List<String>> asked = [];

  /// Whether each pick asked for the photo gallery.
  final List<bool> askedImages = [];

  /// How many times the picker's cached copies were cleared.
  int cleared = 0;

  @override
  Future<void> clearTemporaryFiles() async => cleared++;

  @override
  Future<PickedFile?> pick({
    required List<String> extensions,
    bool images = false,
  }) async {
    asked.add(extensions);
    askedImages.add(images);
    final problem = this.problem;
    if (problem != null) {
      this.problem = null;
      throw PickException(problem);
    }
    return next;
  }
}

/// A small file of [sizeBytes] bytes.
PickedFile pickedFile(String name, {int sizeBytes = 2048}) =>
    PickedFile(name: name, bytes: Uint8List(sizeBytes));

/// A facility's occupancy as `GET …/occupancy` sends it, with one pool.
Map<String, Object?> occupancyJson({
  String lotId = 'lot-1',
  int capacity = 0,
  int parkedApp = 0,
  int parkedWalkIn = 0,
  int bookedUpcoming = 0,
}) {
  final counts = {
    'capacity': capacity,
    'booked_upcoming': bookedUpcoming,
    'parked_now': parkedApp + parkedWalkIn,
    'parked_app': parkedApp,
    'parked_walk_in': parkedWalkIn,
    'free_now': capacity - parkedApp - parkedWalkIn,
  };
  return {
    'data': {
      'parking_lot_id': lotId,
      'as_of': '2026-12-15T04:30:00Z',
      'upcoming_hours': 2,
      'pools': [
        {
          'pool_id': 'pool-car',
          'vehicle_type': {'code': 'car', 'name': 'Car'},
          ...counts,
        },
      ],
      'total': counts,
    },
  };
}

/// A photo taken at the facility, stamped as [PhotoCapture] stamps it.
LocatedPhoto locatedPhoto(String name) => LocatedPhoto(
  file: pickedFile(name),
  latitude: 12.9726,
  longitude: 77.5956,
  accuracyMetres: 6.5,
  capturedAt: DateTime.utc(2026, 12, 15, 4, 30),
);

/// The stamp [locatedPhoto] sends, with [prefix] before each name.
Map<String, String> locatedPhotoFields([String prefix = '']) => {
  '${prefix}latitude': '12.9726000',
  '${prefix}longitude': '77.5956000',
  '${prefix}captured_at': '2026-12-15T04:30:00+00:00',
  '${prefix}accuracy_m': '6.5',
};

/// The phone's camera: hands back [next] (null = backed out), or fails
/// with [problem] once. Never the gallery: there is nothing else to ask.
class FakeCameraService implements CameraService {
  PickedFile? next = pickedFile('IMG_0001.jpg');
  CaptureProblem? problem;
  int taken = 0;

  @override
  Future<PickedFile?> takePhoto() async {
    taken++;
    final problem = this.problem;
    if (problem != null) {
      this.problem = null;
      throw CaptureException(problem);
    }
    return next;
  }
}

/// Stands in for the payment provider's window: records what it was asked
/// to open and reports the outcome the test chose.
class FakeCheckoutLauncher implements CheckoutLauncher {
  FakeCheckoutLauncher([this.outcome = CheckoutOutcome.completed]);

  CheckoutOutcome outcome;

  /// Returned with [CheckoutOutcome.completed]; null like an external wallet.
  CheckoutReceipt? receipt;
  final List<CheckoutRequest> opened = [];

  @override
  Future<CheckoutResult> open(CheckoutRequest request) async {
    opened.add(request);
    return CheckoutResult(
      outcome,
      receipt: outcome == CheckoutOutcome.completed ? receipt : null,
    );
  }
}

/// The phone's location: a fixed [position], or [failure] when set.
class FakeLocationService implements LocationService {
  DevicePosition position = (latitude: 12.9352, longitude: 77.6245);
  LocationFailure? failure;

  /// What the permission allows before [current] asks; granted by default.
  LocationAccess permission = LocationAccess.granted;
  int asked = 0;
  int settingsOpened = 0;

  @override
  Future<DevicePosition> current() async {
    asked++;
    final failure = this.failure;
    if (failure != null) throw LocationException(failure);
    return position;
  }

  /// Accuracy reported with [precise], in metres.
  double accuracyMetres = 8;
  int preciseAsked = 0;

  @override
  Future<PrecisePosition> precise() async {
    preciseAsked++;
    final failure = this.failure;
    if (failure != null) throw LocationException(failure);
    return (
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMetres: accuracyMetres,
    );
  }

  @override
  Future<LocationAccess> access() async => permission;

  /// The moving position: add to it to move the phone. Listened to only
  /// while the "Get there" map is open.
  final StreamController<DevicePosition> moves =
      StreamController<DevicePosition>.broadcast();
  int? lastDistanceFilter;

  Future<void> close() => moves.close();

  @override
  Stream<DevicePosition> watch({int distanceFilterMetres = 20}) {
    lastDistanceFilter = distanceFilterMetres;
    return moves.stream;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// Firebase as the test sets it up. By default not configured, as in a
/// build without the Firebase files: nothing is registered or sent.
class FakePushMessaging implements PushMessaging {
  bool configured = false;
  bool allowed = true;
  String? currentToken = 'fcm-token-0000000000000001';
  int deleted = 0;
  PushData? launchedBy;
  final refreshes = StreamController<String>.broadcast();
  final opened = StreamController<PushData>.broadcast();
  final foreground = StreamController<PushData>.broadcast();

  @override
  Future<bool> start() async => configured;

  @override
  Future<bool> requestPermission() async => configured && allowed;

  @override
  Future<String?> token() async => configured ? currentToken : null;

  @override
  Stream<String> get tokenRefreshes => refreshes.stream;

  @override
  Stream<PushData> get openedMessages => opened.stream;

  @override
  Stream<PushData> get foregroundMessages => foreground.stream;

  @override
  Future<PushData?> launchMessage() async => launchedBy;

  @override
  Future<void> deleteToken() async => deleted++;

  Future<void> close() async {
    await refreshes.close();
    await opened.close();
    await foreground.close();
  }
}

/// Screen-capture protection, recording what is asked instead of
/// reaching the platform.
class FakeSecureScreen implements SecureScreen {
  int holders = 0;

  /// The most requests held at once.
  int peak = 0;

  bool get isSecure => holders > 0;

  @override
  Future<void> acquire() async {
    holders++;
    if (holders > peak) peak = holders;
  }

  @override
  Future<void> release() async {
    if (holders > 0) holders--;
  }
}

/// The camera: returns [next] as if that QR code was scanned.
class FakeQrScanner implements QrScanner {
  String? next;
  int scans = 0;

  @override
  Future<String?> scan(BuildContext context) async {
    scans++;
    return next;
  }
}

/// Stands in for the phone's browser: records each page it was asked to
/// open, and opens it unless [opens] is false.
class FakeLinkOpener implements ExternalLinkOpener {
  bool opens = true;
  final List<Uri> opened = [];

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return opens;
  }
}

/// The plate camera: returns [next] as the numbers read (null = backed out).
class FakePlateReader implements PlateReader {
  List<String>? next;
  int reads = 0;

  @override
  Future<List<String>?> read(BuildContext context) async {
    reads++;
    return next;
  }
}

/// The map: a plain surface. Each tap moves the map by 0.001 degrees north
/// and east, as if the owner dragged it.
class FakeMapView implements MapView {
  static const surface = ValueKey('fake-map');

  MapPoint? lastCenter;

  @override
  Widget build({
    required MapPoint center,
    required double zoom,
    required ValueChanged<MapPoint> onMoved,
  }) {
    lastCenter = center;
    var current = center;
    return GestureDetector(
      key: surface,
      behavior: HitTestBehavior.opaque,
      onTap: () {
        current = (
          latitude: current.latitude + 0.001,
          longitude: current.longitude + 0.001,
        );
        onMoved(current);
      },
      child: const SizedBox.expand(),
    );
  }
}

/// Explore's map: a plain surface with one button per pin, labelled as
/// the pin is. [idle] reports a visible box, as if the map stopped there.
class FakeMarkerMapView implements MarkerMapView {
  static const surface = ValueKey('fake-marker-map');

  static Key pinKey(String id) => ValueKey('pin-$id');

  MapPoint? lastCenter;
  List<MapPin> lastPins = const [];

  /// The room kept free at the bottom in the last build.
  double lastBottomPadding = 0;
  ValueChanged<MapBox>? _onIdle;

  /// The map stops on [box].
  void idle(MapBox box) => _onIdle?.call(box);

  @override
  Widget build({
    required MapPoint center,
    required double zoom,
    required List<MapPin> pins,
    required String? selectedId,
    required ValueChanged<MapBox> onIdle,
    required ValueChanged<String> onPinTap,
    required VoidCallback onMapTap,
    double bottomPadding = 0,
  }) {
    lastCenter = center;
    lastBottomPadding = bottomPadding;
    lastPins = pins;
    _onIdle = onIdle;
    return GestureDetector(
      key: surface,
      behavior: HitTestBehavior.opaque,
      onTap: onMapTap,
      child: Center(
        child: Wrap(
          children: [
            for (final pin in pins)
              TextButton(
                key: pinKey(pin.id),
                onPressed: () => onPinTap(pin.id),
                child: Text(pin.label, semanticsLabel: pin.semanticLabel),
              ),
          ],
        ),
      ),
    );
  }
}

/// Turn-by-turn navigation: records where it was sent.
class FakeDirections implements DirectionsLauncher {
  bool opens = true;
  final List<({MapPoint to, bool twoWheeler})> sent = [];

  @override
  Future<bool> navigate(MapPoint to, {required bool twoWheeler}) async {
    sent.add((to: to, twoWheeler: twoWheeler));
    return opens;
  }
}

/// The "Get there" map: a plain surface listing what it would draw.
class FakeRouteMapView implements RouteMapView {
  static const surface = ValueKey('fake-route-map');

  List<RoutePlace> lastPlaces = const [];
  MapPoint? lastMe;
  MapPoint? lastDestination;

  @override
  Widget build({
    required List<RoutePlace> places,
    required MapPoint destination,
    required MapPoint? me,
  }) {
    lastPlaces = places;
    lastMe = me;
    lastDestination = destination;
    return Column(
      key: surface,
      children: [for (final place in places) Text('pin ${place.title}')],
    );
  }
}

/// Gate mode's remembered choices, in memory.
class InMemoryGatePreferencesStore implements GatePreferencesStore {
  final Map<String, bool> prefersCustomerApp = {};
  final Map<String, String> facilityIds = {};
  final Map<String, bool> ownerGateMode = {};

  @override
  Future<bool> readOwnerGateMode(String userId) async =>
      ownerGateMode[userId] ?? false;

  @override
  Future<void> writeOwnerGateMode(String userId, {required bool value}) async =>
      ownerGateMode[userId] = value;

  @override
  Future<bool> readPrefersCustomerApp(String userId) async =>
      prefersCustomerApp[userId] ?? false;

  @override
  Future<void> writePrefersCustomerApp(
    String userId, {
    required bool value,
  }) async => prefersCustomerApp[userId] = value;

  @override
  Future<String?> readFacilityId(String userId) async => facilityIds[userId];

  @override
  Future<void> writeFacilityId(String userId, String facilityId) async =>
      facilityIds[userId] = facilityId;
}
