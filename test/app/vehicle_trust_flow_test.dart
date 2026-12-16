import 'dart:async';

import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// How far a vehicle is trusted: its badges, "Is this your vehicle?",
/// "Someone else added my vehicle", and the booking refusals about it.
void main() {
  const lotPath = '/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9';

  Future<Harness> start(WidgetTester tester) async {
    final h = Harness(
      token: validToken(),
      now: DateTime.utc(2026, 11, 2, 4, 17),
    );
    h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
    h.http.stubs[lotPath] = lotJson();
    h.http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    return h;
  }

  Future<void> openVehicles(WidgetTester tester) async {
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My vehicles'));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> asking({String id = vehicleId}) => vehicleJson(
    id: id,
    relationship: null,
    ownerNameMatched: false,
    relationshipRequired: true,
  );

  testWidgets('cards show each kind of badge', (tester) async {
    final h = await start(tester);
    h.http.stubs['/vehicles'] = {
      'data': [
        vehicleJson(),
        vehicleJson(
          id: 'v2',
          number: 'KA 02 CD 5678',
          isDefault: false,
          relationship: 'driver',
          ownerNameMatched: false,
        ),
        vehicleJson(
          id: 'v3',
          number: 'KA 03 EF 9012',
          isDefault: false,
          rcVerified: false,
          blocked: true,
          linkStatus: 'suspended',
        ),
      ],
    };
    await openVehicles(tester);

    expect(find.text('Owner'), findsOneWidget);
    expect(find.text('Verified vehicle · Driver'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Suspended – under review'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Blocked'), findsOneWidget);
    expect(find.text('Suspended – under review'), findsOneWidget);
    expect(find.text('RC not verified'), findsOneWidget);
  });

  testWidgets('"Yes, it\'s mine" that does not match asks how it is used', (
    tester,
  ) async {
    final h = await start(tester);
    h.http.stubs['/vehicles'] = {
      'data': [asking()],
    };
    await openVehicles(tester);

    expect(find.text('Tell us whether this vehicle is yours.'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextAction, 'Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Is this your vehicle?'), findsOneWidget);
    expect(
      find.text(
        "We'll match the owner's name on the registration (RC) with the name on your account.",
      ),
      findsOneWidget,
    );

    h.http.respond(200, {'data': asking()});
    await tester.tap(find.text("Yes, it's mine"));
    await tester.pumpAndSettle();
    expect(
      h.http.requests.where((r) => r.method == 'POST').last.path,
      '/vehicles/$vehicleId/owner-check',
    );
    expect(
      find.text(
        "The name on the registration doesn't match your account's name. Tell us how you use this vehicle.",
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Tell us how you use it'));
    await tester.pumpAndSettle();

    h.http.respond(200, {
      'data': vehicleJson(relationship: 'family', ownerNameMatched: false),
    });
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson(relationship: 'family', ownerNameMatched: false)],
    };
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(find.text('Saved.'), findsOneWidget);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
    await tester.pumpAndSettle();

    expect(find.text('Verified vehicle · Family'), findsOneWidget);
    expect(find.text('Tell us whether this vehicle is yours.'), findsNothing);
  });

  testWidgets('adding a vehicle asks "Is this your vehicle?" at once', (
    tester,
  ) async {
    final h = await start(tester);
    await openVehicles(tester);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add a vehicle'));
    await tester.pumpAndSettle();

    h.http.respond(201, {'data': asking()});
    await tester.enterText(find.byType(TextField).first, 'KA01AB1234');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Check and add'));
    await tester.pumpAndSettle();
    expect(find.text('Is this your vehicle?'), findsOneWidget);

    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    h.http.respond(200, {
      'data': vehicleJson(relationship: 'rented', ownerNameMatched: false),
    });
    h.http.respond(200, {
      'data': vehicleJson(relationship: 'rented', ownerNameMatched: false),
    });
    await tester.tap(find.text('Rented'));
    await tester.pumpAndSettle();
    expect(
      h.http.requests.any(
        (r) =>
            r.method == 'PUT' && r.path == '/vehicles/$vehicleId/relationship',
      ),
      isTrue,
    );
    await tester.tap(find.widgetWithText(PrimaryButton, 'Done').last);
    await tester.pumpAndSettle();
    expect(find.text('Verified vehicle · Rented'), findsOneWidget);
  });

  testWidgets('a misuse report says the other accounts are paused', (
    tester,
  ) async {
    final h = await start(tester);
    h.http.stubs['/vehicles'] = {
      'data': [vehicleJson(canReportMisuse: true)],
    };
    await openVehicles(tester);

    await tester.tap(find.byTooltip('Options for KA 01 AB 1234'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Someone else added my vehicle'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Tell our team. While they review it, the vehicle is paused on the other accounts that added it.',
      ),
      findsOneWidget,
    );

    h.http.respond(422, apiError('VEHICLE_NO_OTHER_ACCOUNTS'));
    await tester.tap(find.widgetWithText(PrimaryButton, 'Send report'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "No other account has added this vehicle, so there's nothing to report.",
      ),
      findsOneWidget,
    );

    h.http.respond(201, {
      'data': {
        'id': 'r1',
        'registration_number': 'KA 01 AB 1234',
        'status': 'open',
        'suspended_links': 2,
        'created_at': '2026-11-02T04:20:00Z',
      },
    });
    await tester.enterText(find.byType(TextField), 'Seen at the mall');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Send report'));
    await tester.pumpAndSettle();
    final report = h.http.requests.lastWhere((r) => r.method == 'POST');
    expect(report.path, '/vehicles/$vehicleId/misuse-reports');
    expect(report.data, {'note': 'Seen at the mall'});
    expect(
      find.text(
        'Report sent. 2 other accounts are paused while our team reviews it.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a removed plate cannot be added again, and says why', (
    tester,
  ) async {
    final h = await start(tester);
    await openVehicles(tester);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add a vehicle'));
    await tester.pumpAndSettle();

    h.http.respond(409, apiError('VEHICLE_LINK_REMOVED'));
    await tester.enterText(find.byType(TextField).first, 'KA01AB1234');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Check and add'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Our team removed this vehicle from your account'),
      findsOneWidget,
    );
  });

  group('the RC owner-name check', () {
    Future<Harness> atQuestion(
      WidgetTester tester, {
      String? name = 'Asha',
    }) async {
      final h = Harness(
        token: validToken(),
        now: DateTime.utc(2026, 11, 2, 4, 17),
      );
      h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
      h.http.stubs[lotPath] = lotJson();
      h.http.respond(200, {'data': userJson(name: name)});
      await tester.pumpWidget(
        ProviderScope(overrides: h.overrides, child: const App()),
      );
      await tester.pumpAndSettle();
      h.http.stubs['/vehicles'] = {
        'data': [asking()],
      };
      await openVehicles(tester);
      await tester.tap(find.widgetWithText(TextAction, 'Confirm'));
      await tester.pumpAndSettle();
      return h;
    }

    List<RequestOptions> ownerChecks(Harness h) => [
      for (final r in h.http.requests)
        if (r.path == '/vehicles/$vehicleId/owner-check') r,
    ];

    testWidgets('shows the profile name it compares with', (tester) async {
      await atQuestion(tester);
      expect(
        find.text(
          "We compare the owner's name on the RC with your profile name: 'Asha'.",
        ),
        findsOneWidget,
      );
      expect(find.text('Update your name'), findsNothing);
    });

    testWidgets('a placeholder profile name is suggested to be updated', (
      tester,
    ) async {
      await atQuestion(tester, name: 'Customer');
      expect(
        find.text(
          "Your profile doesn't have your real name yet. Update it to match the RC before you check, or the names won't match.",
        ),
        findsOneWidget,
      );
      expect(find.text('Update your name'), findsOneWidget);
    });

    testWidgets('a match says so', (tester) async {
      final h = await atQuestion(tester);
      h.http.respond(200, {
        'data': vehicleJson(
          ownerCheck: {
            'result': 'matched',
            'compared_with': 'Asha',
            'source': 'rto',
          },
        ),
      });
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pumpAndSettle();
      expect(
        find.text("Confirmed: you're the registered owner."),
        findsOneWidget,
      );
      expect(ownerChecks(h).single.headers['Idempotency-Key'], isNotEmpty);
    });

    testWidgets('no match names the account name and offers both ways', (
      tester,
    ) async {
      final h = await atQuestion(tester);
      h.http.respond(200, {
        'data': {
          ...asking(),
          'owner_check': {
            'result': 'not_matched',
            'compared_with': 'Asha',
            'source': 'recent_answer',
          },
        },
      });
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "The registration owner's name doesn't match your account name ('Asha'). If it's yours, update your profile name to match the RC, or tell us how you use this vehicle.",
        ),
        findsOneWidget,
      );
      expect(find.text('Update your name'), findsOneWidget);
      await tester.tap(find.text('Tell us how you use it'));
      await tester.pumpAndSettle();
      expect(find.text('Family'), findsOneWidget);
    });

    testWidgets('already checked offers the name and the relationship', (
      tester,
    ) async {
      final h = await atQuestion(tester);
      h.http.respond(409, apiError('VEHICLE_OWNER_ALREADY_CHECKED'));
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "We've already checked this vehicle's owner. The registration owner's name doesn't match your account name.",
        ),
        findsOneWidget,
      );
      expect(find.text('Update your name'), findsOneWidget);
      expect(find.text('Tell us how you use it'), findsOneWidget);

      await tester.tap(find.text('Update your name'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Asha'), findsOneWidget);
    });

    testWidgets('a check in progress is retried once with the same key', (
      tester,
    ) async {
      final h = await atQuestion(tester);
      h.http
        ..respond(409, apiError('PROVIDER_CHECK_IN_PROGRESS'))
        ..respond(200, {'data': vehicleJson()});
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pumpAndSettle();

      final sent = ownerChecks(h);
      expect(sent, hasLength(2));
      expect(
        sent[1].headers['Idempotency-Key'],
        sent[0].headers['Idempotency-Key'],
      );
      expect(h.retryWaits, [const Duration(seconds: 5)]);
      expect(
        find.text("Confirmed: you're the registered owner."),
        findsOneWidget,
      );
    });

    testWidgets('still in progress shows "Try again", which keeps the key', (
      tester,
    ) async {
      final h = await atQuestion(tester);
      h.http
        ..respond(409, apiError('PROVIDER_CHECK_IN_PROGRESS'))
        ..respond(409, apiError('PROVIDER_CHECK_IN_PROGRESS'));
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'A check is already in progress. Try again in a few seconds.',
        ),
        findsOneWidget,
      );

      h.http.respond(200, {'data': vehicleJson()});
      await tester.tap(find.widgetWithText(TextAction, 'Try again'));
      await tester.pumpAndSettle();
      final keys = {
        for (final r in ownerChecks(h)) r.headers['Idempotency-Key'],
      };
      expect(ownerChecks(h), hasLength(3));
      expect(keys, hasLength(1));
      expect(
        find.text("Confirmed: you're the registered owner."),
        findsOneWidget,
      );
    });

    testWidgets('a lost answer is retried with the same key', (tester) async {
      final h = await atQuestion(tester);
      h.http.respond(503, apiError('SERVICE_UNAVAILABLE'));
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pumpAndSettle();
      h.http.respond(409, apiError('VEHICLE_OWNER_ALREADY_CHECKED'));
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pumpAndSettle();
      final sent = ownerChecks(h);
      expect(
        sent[1].headers['Idempotency-Key'],
        sent[0].headers['Idempotency-Key'],
      );
    });

    testWidgets('a double tap sends one request', (tester) async {
      final h = await atQuestion(tester);
      final release = Completer<void>();
      h.http.respondLater(200, {'data': vehicleJson()}, release: release);
      await tester.tap(find.text("Yes, it's mine"));
      await tester.pump();
      await tester.tap(find.text("Yes, it's mine"), warnIfMissed: false);
      await tester.pump();
      release.complete();
      await tester.pumpAndSettle();
      expect(ownerChecks(h), hasLength(1));
    });
  });

  testWidgets('a vehicle matched on add is the owner without the question', (
    tester,
  ) async {
    final h = await start(tester);
    await openVehicles(tester);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add a vehicle'));
    await tester.pumpAndSettle();

    h.http.respond(201, {
      'data': vehicleJson(
        ownerCheck: {
          'result': 'matched',
          'compared_with': 'Asha',
          'source': 'recent_answer',
        },
      ),
    });
    await tester.enterText(find.byType(TextField).first, 'KA01AB1234');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Check and add'));
    await tester.pumpAndSettle();
    expect(find.text('Is this your vehicle?'), findsNothing);
    expect(
      find.text("Vehicle added. Confirmed: you're the registered owner."),
      findsOneWidget,
    );
    final add = h.http.requests.lastWhere((r) => r.method == 'POST');
    expect(add.headers['Idempotency-Key'], isNotEmpty);
  });

  group('booking refusals about the vehicle', () {
    Future<Harness> atReview(WidgetTester tester, Object vehicle) async {
      final h = await start(tester);
      h.http.stubs['/vehicles'] = {
        'data': [vehicle],
      };
      await tester.tap(find.text('MG Road Metro Parking'));
      await tester.pumpAndSettle();
      h.http
        ..respond(200, quoteJson())
        ..respond(200, availabilityJson());
      await tester.tap(find.widgetWithText(PrimaryButton, 'Book'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
      await tester.pumpAndSettle();
      return h;
    }

    Future<void> book(WidgetTester tester, Harness h, String code) async {
      h.http.respond(
        code == 'VEHICLE_ALREADY_BOOKED' ? 409 : 422,
        apiError(code),
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Book parking'));
      await tester.pumpAndSettle();
    }

    testWidgets('relationship required opens the question, then books', (
      tester,
    ) async {
      // The vehicle step allowed it; the API asks anyway.
      final h = await atReview(tester, vehicleJson());
      h.http.stubs['/vehicles/$vehicleId'] = {'data': asking()};
      await book(tester, h, 'VEHICLE_RELATIONSHIP_REQUIRED');

      // The question opened by itself.
      expect(find.text("Yes, it's mine"), findsOneWidget);
      await tester.tap(find.text('No'));
      await tester.pumpAndSettle();
      h.http.respond(200, {
        'data': vehicleJson(relationship: 'company', ownerNameMatched: false),
      });
      await tester.tap(find.text('Company'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Done'));
      await tester.pumpAndSettle();

      // Back on review, with what to do next.
      expect(
        find.text(
          "Before booking with this vehicle, tell us whether it's yours.",
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextAction, 'Confirm this vehicle'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(PrimaryButton, 'Book parking'),
        findsOneWidget,
      );
    });

    testWidgets('blocked, paused and unverified refusals go back to the vehicle', (
      tester,
    ) async {
      final h = await atReview(tester, vehicleJson());
      await book(tester, h, 'VEHICLE_BLOCKED');
      expect(
        find.text(
          "This vehicle is blocked and can't be booked. Choose another vehicle.",
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextAction, 'Change vehicle'), findsOneWidget);

      await book(tester, h, 'VEHICLE_LINK_SUSPENDED');
      expect(
        find.text(
          'This vehicle is paused on your account while our team reviews a report. Choose another vehicle for now.',
        ),
        findsOneWidget,
      );

      await book(tester, h, 'VEHICLE_RC_NOT_VERIFIED');
      expect(
        find.text(
          "This vehicle's registration (RC) isn't verified, so it can't be booked. Choose another vehicle.",
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(TextAction, 'Change vehicle'));
      await tester.pumpAndSettle();
      expect(find.text('Which vehicle?'), findsOneWidget);
    });

    testWidgets('a vehicle already booked then offers another time', (
      tester,
    ) async {
      final h = await atReview(tester, vehicleJson());
      await book(tester, h, 'VEHICLE_ALREADY_BOOKED');
      expect(
        find.text(
          'This vehicle already has a booking at that time. Choose another vehicle or another time.',
        ),
        findsOneWidget,
      );
      expect(find.text('Change time'), findsWidgets);
    });
  });
}
