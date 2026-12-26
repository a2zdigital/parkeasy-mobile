import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/gate/data/gate_preferences.dart';
import 'package:app/features/gate/data/gate_repository.dart';
import 'package:app/features/gate/data/guard_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The signed-in user's public ID, or null when signed out.
final _userIdProvider = Provider.autoDispose<String?>(
  (ref) => ref.watch(
    sessionControllerProvider.select(
      (session) => session is SignedIn ? session.user.id : null,
    ),
  ),
);

/// Whether this attendant chose the customer app over gate mode on this
/// phone. False (gate mode) until they choose.
final prefersCustomerAppProvider =
    AsyncNotifierProvider.autoDispose<PrefersCustomerAppNotifier, bool>(
      PrefersCustomerAppNotifier.new,
    );

class PrefersCustomerAppNotifier extends AutoDisposeAsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final userId = ref.watch(_userIdProvider);
    if (userId == null) return false;
    return ref
        .watch(gatePreferencesStoreProvider)
        .readPrefersCustomerApp(userId);
  }

  /// Switches between gate mode and the customer app, and remembers it.
  Future<void> choose({required bool customerApp}) async {
    final userId = ref.read(_userIdProvider);
    if (userId == null) return;
    state = AsyncData(customerApp);
    await ref
        .read(gatePreferencesStoreProvider)
        .writePrefersCustomerApp(userId, value: customerApp);
  }
}

/// Whether this owner switched to gate mode on this phone. False (the
/// owner app) until they choose.
final ownerGateModeProvider =
    AsyncNotifierProvider.autoDispose<OwnerGateModeNotifier, bool>(
      OwnerGateModeNotifier.new,
    );

class OwnerGateModeNotifier extends AutoDisposeAsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final userId = ref.watch(_userIdProvider);
    if (userId == null) return false;
    return ref.watch(gatePreferencesStoreProvider).readOwnerGateMode(userId);
  }

  /// Switches between gate mode and the owner app, and remembers it.
  Future<void> choose({required bool gate}) async {
    final userId = ref.read(_userIdProvider);
    if (userId == null) return;
    state = AsyncData(gate);
    await ref
        .read(gatePreferencesStoreProvider)
        .writeOwnerGateMode(userId, value: gate);
  }
}

/// Whether the signed-in person is in gate mode. An attendant (has at
/// least one gate facility) opens into it unless they chose the customer
/// app; null while that is still being found out, so the app can wait on
/// its start screen instead of flashing the customer area. An owner is in
/// it only after switching to it, and is never kept waiting.
final gateModeProvider = Provider.autoDispose<bool?>((ref) {
  final session = ref.watch(sessionControllerProvider);
  if (session is! SignedIn) return false;
  if (session.user.isOwner) {
    final chosen = ref.watch(ownerGateModeProvider).valueOrNull ?? false;
    if (!chosen) return false;
    return ref.watch(gateFacilitiesProvider).valueOrNull?.isNotEmpty ?? false;
  }
  final facilities = ref.watch(gateFacilitiesProvider);
  if (!facilities.hasValue) return null;
  if (facilities.requireValue.isEmpty) return false;
  // Signed in with a Guard ID: the gate and nothing else, for the whole
  // duty shift.
  final guard = ref.watch(guardSessionProvider);
  if (guard.isLoading && !guard.hasValue) return null;
  if (guard.valueOrNull != null) return true;
  final prefersCustomer = ref.watch(prefersCustomerAppProvider);
  if (!prefersCustomer.hasValue) return null;
  return !prefersCustomer.requireValue;
});

/// The facility last chosen on this phone, as stored; see
/// [currentGateFacilityProvider] for the one in use.
final chosenGateFacilityIdProvider =
    AsyncNotifierProvider.autoDispose<ChosenGateFacilityNotifier, String?>(
      ChosenGateFacilityNotifier.new,
    );

class ChosenGateFacilityNotifier extends AutoDisposeAsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    final userId = ref.watch(_userIdProvider);
    if (userId == null) return null;
    return ref.watch(gatePreferencesStoreProvider).readFacilityId(userId);
  }

  Future<void> choose(String facilityId) async {
    final userId = ref.read(_userIdProvider);
    if (userId == null) return;
    state = AsyncData(facilityId);
    await ref
        .read(gatePreferencesStoreProvider)
        .writeFacilityId(userId, facilityId);
  }
}

/// The facility the gate app works at: the one chosen on this phone while
/// the attendant still has it, else the first. Null while loading or when
/// there are none.
final currentGateFacilityProvider = Provider.autoDispose<GateFacility?>((ref) {
  final facilities = ref.watch(gateFacilitiesProvider).valueOrNull;
  if (facilities == null || facilities.isEmpty) return null;
  final chosen = ref.watch(chosenGateFacilityIdProvider).valueOrNull;
  return facilities.where((f) => f.id == chosen).firstOrNull ??
      facilities.first;
});
