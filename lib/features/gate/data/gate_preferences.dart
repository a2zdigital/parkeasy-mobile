import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// What the gate app remembers on this phone, per signed-in user: whether
/// an attendant chose the customer app instead of gate mode, and the
/// facility last worked. Nothing secret; kept beside the token only because
/// that is the app's one local store.
abstract interface class GatePreferencesStore {
  Future<bool> readPrefersCustomerApp(String userId);
  Future<void> writePrefersCustomerApp(String userId, {required bool value});
  Future<String?> readFacilityId(String userId);
  Future<void> writeFacilityId(String userId, String facilityId);
}

final gatePreferencesStoreProvider = Provider<GatePreferencesStore>(
  (ref) => SecureGatePreferencesStore(),
);

class SecureGatePreferencesStore implements GatePreferencesStore {
  SecureGatePreferencesStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  static String _modeKey(String userId) => 'gate.$userId.customer_app';
  static String _facilityKey(String userId) => 'gate.$userId.facility';

  @override
  Future<bool> readPrefersCustomerApp(String userId) async =>
      await _storage.read(key: _modeKey(userId)) == '1';

  @override
  Future<void> writePrefersCustomerApp(String userId, {required bool value}) =>
      _storage.write(key: _modeKey(userId), value: value ? '1' : '0');

  @override
  Future<String?> readFacilityId(String userId) =>
      _storage.read(key: _facilityKey(userId));

  @override
  Future<void> writeFacilityId(String userId, String facilityId) =>
      _storage.write(key: _facilityKey(userId), value: facilityId);
}
