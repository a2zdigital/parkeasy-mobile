import 'package:app/core/api/api_client.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a gate guard's owner lets them do. Owners, and attendants added by
/// mobile number, are not guards: they may do everything at the gate.
class GuardAccess {
  const GuardAccess({
    this.parkWalkIns = true,
    this.collectPayment = true,
    this.seeParked = true,
    this.seeArriving = true,
  });

  factory GuardAccess.fromJson(Map<String, dynamic> json) => GuardAccess(
    parkWalkIns: json['park_walk_ins'] != false,
    collectPayment: json['collect_payment'] != false,
    seeParked: json['see_parked'] != false,
    seeArriving: json['see_arriving'] != false,
  );

  static const everything = GuardAccess();

  final bool parkWalkIns;
  final bool collectPayment;
  final bool seeParked;
  final bool seeArriving;

  Map<String, bool> toJson() => {
    'park_walk_ins': parkWalkIns,
    'collect_payment': collectPayment,
    'see_parked': seeParked,
    'see_arriving': seeArriving,
  };

  GuardAccess copyWith({
    bool? parkWalkIns,
    bool? collectPayment,
    bool? seeParked,
    bool? seeArriving,
  }) => GuardAccess(
    parkWalkIns: parkWalkIns ?? this.parkWalkIns,
    collectPayment: collectPayment ?? this.collectPayment,
    seeParked: seeParked ?? this.seeParked,
    seeArriving: seeArriving ?? this.seeArriving,
  );
}

/// The guard signed in on this phone with their Guard ID and PIN: who they
/// are, when their duty started, and what they may do.
class GuardSession {
  const GuardSession({
    required this.guardId,
    required this.name,
    required this.onDutySince,
    required this.dutyEndsBy,
    required this.access,
  });

  factory GuardSession.fromJson(Map<String, dynamic> json) => GuardSession(
    guardId: json['guard_id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    onDutySince: DateTime.parse(json['on_duty_since'] as String),
    dutyEndsBy: DateTime.parse(json['duty_ends_by'] as String),
    access: GuardAccess.fromJson(
      (json['access'] as Map?)?.cast<String, dynamic>() ?? const {},
    ),
  );

  final String guardId;
  final String name;
  final DateTime onDutySince;
  final DateTime dutyEndsBy;
  final GuardAccess access;
}

/// This phone's guard session, or null when the person signed in another
/// way (an owner, or someone added by mobile number). Read again for each
/// signed-in person.
final guardSessionProvider = FutureProvider.autoDispose<GuardSession?>((
  ref,
) async {
  final userId = ref.watch(
    sessionControllerProvider.select(
      (session) => session is SignedIn ? session.user.id : null,
    ),
  );
  if (userId == null) return null;
  final envelope = await ref.watch(apiClientProvider).get('/gate/me');
  final data = envelope['data'];
  if (data is! Map) return null;
  return GuardSession.fromJson(data.cast<String, dynamic>());
});

/// What the person at the gate may do: everything unless they are a guard.
final gateAccessProvider = Provider.autoDispose<GuardAccess>(
  (ref) =>
      ref.watch(guardSessionProvider).valueOrNull?.access ??
      GuardAccess.everything,
);

/// Signing in with a Guard ID and PIN.
Future<Map<String, dynamic>> guardSignInRequest(
  ApiClient api, {
  required String guardId,
  required String pin,
  required String deviceName,
}) async => ApiClient.object(
  await api.post(
    '/auth/guard/sign-in',
    body: {'guard_id': guardId, 'pin': pin, 'device_name': deviceName},
  ),
);
