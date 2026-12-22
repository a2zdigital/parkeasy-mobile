import 'package:app/core/api/api_error_code.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/state/vehicle_trust_notifier.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';

void main() {
  late Harness h;
  late ProviderContainer container;

  setUp(() {
    h = Harness();
    container = h.container();
    addTearDown(container.dispose);
    container
      ..listen(vehicleConfirmProvider(vehicleId), (_, _) {})
      ..listen(misuseReportProvider(vehicleId), (_, _) {});
  });

  VehicleConfirmState confirm() =>
      container.read(vehicleConfirmProvider(vehicleId));
  VehicleConfirmNotifier confirming() =>
      container.read(vehicleConfirmProvider(vehicleId).notifier);

  test('"Yes, it\'s mine" with a matching name makes them the owner', () async {
    h.http.respond(200, {'data': vehicleJson()});

    await confirming().checkOwner();

    expect(h.http.last.path, '/vehicles/$vehicleId/owner-check');
    expect(confirm().step, ConfirmStep.done);
    expect(confirm().outcome, ConfirmOutcome.owner);
  });

  test('a name that does not match offers the relationship', () async {
    h.http.respond(200, {
      'data': vehicleJson(
        relationship: null,
        ownerNameMatched: false,
        relationshipRequired: true,
        ownerCheck: {
          'result': 'not_matched',
          'compared_with': 'Asha',
          'source': 'rto',
        },
      ),
    });

    await confirming().checkOwner();
    expect(confirm().step, ConfirmStep.notMatched);
    expect(confirm().ownerNotMatched, isTrue);
    expect(confirm().ownerCheck?.comparedWith, 'Asha');

    confirming().notMine();
    expect(confirm().step, ConfirmStep.relationship);
    confirming().back();
    expect(confirm().step, ConfirmStep.notMatched);
    confirming().notMine();

    h.http.respond(200, {
      'data': vehicleJson(relationship: 'family', ownerNameMatched: false),
    });
    await confirming().choose(VehicleRelationship.family);
    expect(h.http.lastBody, {'relationship': 'family'});
    expect(confirm().step, ConfirmStep.done);
    expect(confirm().outcome, ConfirmOutcome.relationship);
  });

  test('already checked offers the same two ways, without a check', () async {
    h.http.respond(409, apiError('VEHICLE_OWNER_ALREADY_CHECKED'));
    await confirming().checkOwner();
    expect(confirm().step, ConfirmStep.notMatched);
    expect(confirm().alreadyChecked, isTrue);
    expect(confirm().failure, isNull);
  });

  test('"No" chooses a relationship; a refusal can be retried', () async {
    confirming().notMine();
    expect(confirm().step, ConfirmStep.relationship);

    h.http.respond(429, apiError('VEHICLE_LOOKUP_LIMIT_REACHED'));
    await confirming().choose(VehicleRelationship.rented);
    expect(confirm().step, ConfirmStep.relationship);
    expect(confirm().failure?.code, ApiErrorCode.vehicleLookupLimitReached);

    confirming().back();
    expect(confirm().step, ConfirmStep.ask);
  });

  test('an owner check the RTO cannot answer stays on the question', () async {
    h.http.respond(503, apiError('RC_CHECK_UNAVAILABLE'));

    await confirming().checkOwner();

    expect(confirm().step, ConfirmStep.ask);
    expect(confirm().failure?.code, ApiErrorCode.rcCheckUnavailable);
    expect(confirm().isBusy, isFalse);
  });

  test('already the name-matched owner (409) is treated as answered', () async {
    confirming().notMine();
    h.http.respond(409, apiError('VEHICLE_RELATIONSHIP_FIXED'));

    await confirming().choose(VehicleRelationship.driver);

    expect(confirm().step, ConfirmStep.done);
    expect(confirm().outcome, ConfirmOutcome.owner);
  });

  test('a misuse report sends the note and says who was paused', () async {
    h.http.respond(201, {
      'data': {
        'id': 'r1',
        'registration_number': 'KA 01 AB 1234',
        'status': 'open',
        'suspended_links': 1,
        'created_at': '2026-11-02T04:00:00Z',
      },
    });

    await container
        .read(misuseReportProvider(vehicleId).notifier)
        .send(note: '  ');

    expect(h.http.lastBody, <String, Object?>{});
    expect(
      container.read(misuseReportProvider(vehicleId)).sent?.suspendedLinks,
      1,
    );
  });

  test('a misuse report the API refuses is explained', () async {
    h.http.respond(422, apiError('VEHICLE_NO_OTHER_ACCOUNTS'));

    await container
        .read(misuseReportProvider(vehicleId).notifier)
        .send(note: 'Seen at the mall');

    expect(h.http.lastBody, {'note': 'Seen at the mall'});
    final state = container.read(misuseReportProvider(vehicleId));
    expect(state.failure?.code, ApiErrorCode.vehicleNoOtherAccounts);
    expect(state.sent, isNull);
  });
}
