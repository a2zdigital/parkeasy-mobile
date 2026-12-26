import 'package:app/app/app.dart';
import 'package:app/app/routes.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import '../support/owner_onboarding.dart';

/// The owner's way in: one details screen, then the guided set-up of a
/// facility, through the real router and screens.
void main() {
  const lots = '/owner/parking-lots';
  const lot = '$lots/$facilityId';

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  /// A tall screen, so the whole form is built.
  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(1170, 5000);
    addTearDown(tester.view.resetPhysicalSize);
  }

  Future<Harness> atDetails(WidgetTester tester) async {
    tall(tester);
    final h = Harness(token: validToken());
    h.tokens.registrationIntent = 'owner';
    h.http.respond(200, {'data': userJson(name: 'Asha Rao')});
    h.http.respond(404, apiError('OWNER_PROFILE_NOT_FOUND'));
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Your details'), findsOneWidget);
    return h;
  }

  group('owner details', () {
    testWidgets('each check shows on its field; a failed one is fixed there', (
      tester,
    ) async {
      final h = await atDetails(tester);
      // No screenshots while identity and bank details are on screen.
      expect(h.secureScreen.isSecure, isTrue);
      // Aadhaar needs an application first, and says so.
      expect(find.text('Verify Aadhaar with DigiLocker'), findsNothing);

      await fillOwnerDetails(tester);
      await enterOwnerField(tester, 'UPI ID', 'asha@okhdfc');
      h.http.respond(
        200,
        onboardingJson(
          status: 'needs_attention',
          fields: [
            fieldJson(
              'pan',
              'failed',
              message: 'The name on this PAN does not match.',
            ),
            fieldJson(
              'bank_account',
              'verified',
              message: 'The bank has ASHA RAO.',
            ),
            fieldJson(
              'upi_id',
              'pending',
              message: 'Your UPI ID is saved. It could not be checked.',
            ),
            fieldJson('gstin', 'not_provided'),
          ],
        ),
      );
      await sendOwnerDetails(tester);

      expect((writes(h).single.data as Map)['upi_id'], 'asha@okhdfc');
      // Still here: something needs a fix.
      expect(find.textContaining('Some details need a fix'), findsOneWidget);
      expect(find.text('The name on this PAN does not match.'), findsOneWidget);
      expect(find.text('Verified · The bank has ASHA RAO.'), findsOneWidget);
      expect(
        find.text('Checking · Your UPI ID is saved. It could not be checked.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Verified'), findsNothing);
      expect(find.bySemanticsLabel('Verified'), findsWidgets);
      // Now the application exists, Aadhaar can be verified.
      expect(find.text('Verify Aadhaar with DigiLocker'), findsOneWidget);

      // Changing the PAN clears what was said about the old one.
      await enterOwnerField(tester, 'PAN', 'ABCPE1234G');
      await tester.pumpAndSettle();
      expect(find.text('The name on this PAN does not match.'), findsNothing);

      // Sent again, it is accepted and the owner moves on.
      h.http.respond(200, onboardingJson());
      h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
      await sendOwnerDetails(tester);
      expect(find.text("We're confirming your details"), findsOneWidget);
      final keys = {
        for (final write in writes(h)) write.headers['Idempotency-Key'],
      };
      expect(keys, hasLength(2), reason: 'a new attempt, a new key');
    });

    testWidgets("the API's refusals land on the fields they name", (
      tester,
    ) async {
      final h = await atDetails(tester);
      await fillOwnerDetails(tester);
      h.http.respond(
        422,
        apiError(
          'VALIDATION_FAILED',
          details: {
            'pan': ['This PAN is already used by another owner.'],
            'bank_account.ifsc': ['Please check the IFSC.'],
            'date_of_birth': ['Enter a date before today.'],
          },
        ),
      );
      await sendOwnerDetails(tester);

      expect(
        find.text('This PAN is already used by another owner.'),
        findsOneWidget,
      );
      expect(find.text('Please check the IFSC.'), findsOneWidget);
      expect(find.text('Enter a date before today.'), findsOneWidget);
      expect(find.text("We're confirming your details"), findsNothing);

      // Correcting a field takes its message away.
      await enterOwnerField(tester, 'IFSC', 'HDFC0004321');
      await tester.pumpAndSettle();
      expect(find.text('Please check the IFSC.'), findsNothing);
    });

    testWidgets('mistakes are caught before anything is sent', (tester) async {
      final h = await atDetails(tester);
      await fillOwnerDetails(tester);
      await enterOwnerField(tester, 'Account number again', '987654321');
      await enterOwnerField(tester, 'UPI ID', 'not-a-upi');
      await sendOwnerDetails(tester);

      expect(find.text("The two account numbers don't match."), findsOneWidget);
      expect(find.text('Enter a UPI ID like name@bank.'), findsOneWidget);
      expect(writes(h), isEmpty);
    });

    testWidgets('re-entering fills in what is on file', (tester) async {
      tall(tester);
      final h = Harness(token: validToken());
      h.tokens.registrationIntent = 'owner';
      h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
      h.http.stubs['/owner/bank-account'] = {
        'data': {
          'id': 'b1',
          'account_holder_name': 'Asha Rao',
          'account_number_masked': 'XXXXXX6789',
          'ifsc': 'HDFC0001234',
          'status': 'verified',
          'name_at_bank': 'ASHA RAO',
          'checked_at': '2026-11-02T04:00:00Z',
        },
      };
      h.http.respond(200, {'data': userJson(name: 'Asha Rao')});
      await tester.pumpWidget(
        ProviderScope(overrides: h.overrides, child: const App()),
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextField, 'Asha Rao'), findsWidgets);
      expect(
        find.widgetWithText(TextField, 'Ravi Parking Services'),
        findsOneWidget,
      );
      final ifsc = tester.widget<TextField>(
        find.descendant(
          of: find.bySemanticsLabel('IFSC'),
          matching: find.byType(TextField),
        ),
      );
      expect(ifsc.controller!.text, 'HDFC0001234');
      // A masked number is shown, never filled in.
      expect(
        find.text('On file: XXXXXX6789. Enter it again to send it.'),
        findsOneWidget,
      );
    });
  });

  group('guided facility set-up', () {
    Map<String, dynamic> withProgress({
      Map<String, bool> steps = const {},
      bool canSubmit = false,
      List<Map<String, Object?>> gates = const [],
      String status = 'draft',
      List<String> required = const ['details', 'hours', 'rates', 'gates'],
    }) {
      final json = facilityJson(status: status, withPool: true);
      final data = json['data'] as Map<String, dynamic>;
      data['gates'] = gates;
      data['setup_progress'] = {
        'steps': {
          for (final step in [
            'details',
            'location',
            'photos',
            'amenities',
            'gates',
            'rates',
            'hours',
          ])
            step: steps[step] ?? false,
        },
        'required': required,
        'can_submit': canSubmit,
      };
      return json;
    }

    Future<Harness> atSetup(
      WidgetTester tester,
      Map<String, dynamic> facility,
    ) async {
      tall(tester);
      final h = Harness(token: validToken());
      h.http.stubs['/owner/bookings'] = pageJson(const []);
      h.http.stubs[lots] = pageJson([facility['data']]);
      h.http.stubs[lot] = facility;
      h.http.respond(200, {
        'data': userJson(roles: ['customer', 'owner']),
      });
      await tester.pumpWidget(
        ProviderScope(overrides: h.overrides, child: const App()),
      );
      await tester.pumpAndSettle();
      GoRouter.of(
        tester.element(find.byType(Scaffold).first),
      ).go(Routes.ownerFacilitySetup(facilityId));
      await tester.pumpAndSettle();
      expect(find.text('Set up your facility'), findsOneWidget);
      return h;
    }

    testWidgets('shows each step as the API counts it, and what is next', (
      tester,
    ) async {
      final h = await atSetup(
        tester,
        withProgress(steps: {'details': true, 'rates': true, 'photos': true}),
      );

      expect(find.text('2 of 4 required steps done'), findsOneWidget);
      expect(find.text('Required'), findsNWidgets(4));
      expect(find.text('Optional · helps approval'), findsNWidgets(2));
      expect(find.text('Done'), findsNWidgets(3));
      // Gates, the first required step not done, is next.
      final next = find.widgetWithText(PrimaryButton, 'Continue: Gates');
      expect(next, findsOneWidget);
      expect(find.text('Submit for approval'), findsNothing);
      expect(
        find.textContaining('Still needed: Gates, Opening hours'),
        findsOne,
      );

      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(find.text('No gates yet'), findsOneWidget);
      expect(writes(h), isEmpty);
    });

    testWidgets('Submit is offered once the API says it can be submitted', (
      tester,
    ) async {
      final ready = withProgress(
        steps: {'details': true, 'gates': true, 'rates': true, 'hours': true},
        canSubmit: true,
      );
      final h = await atSetup(tester, ready);
      expect(find.text('4 of 4 required steps done'), findsOneWidget);

      h.http.respond(200, {'data': <String, Object?>{}});
      h.http.stubs[lot] = withProgress(status: 'approved', canSubmit: false);
      await tester.tap(
        find.widgetWithText(PrimaryButton, 'Submit for approval'),
      );
      await tester.pumpAndSettle();

      expect(writes(h).single.path, '$lot/submit');
      // The facility's standing, then the way to it.
      expect(find.text('Open facility'), findsOneWidget);
      expect(find.text('Submit for approval'), findsNothing);
    });

    testWidgets('a gate is added with its pin and listed', (tester) async {
      final h = await atSetup(tester, withProgress(steps: {'details': true}));
      await tester.tap(find.text('4. Gates'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SecondaryButton, 'Add a gate'));
      await tester.pumpAndSettle();

      // Nothing is sent until the name, type and pin are there.
      await tester.tap(find.widgetWithText(PrimaryButton, 'Save gate'));
      await tester.pumpAndSettle();
      expect(find.text('Choose what the gate is for.'), findsOneWidget);
      expect(find.text('Pin the gate on the map.'), findsOneWidget);
      expect(writes(h), isEmpty);

      await enterOwnerField(tester, 'Gate name', 'Main gate');
      await tester.tap(find.text('Entry'));
      await tester.tap(find.text('Pin the gate on the map'));
      await tester.pumpAndSettle();
      // The map opens on the facility.
      expect(h.maps.lastCenter, (latitude: 12.9756, longitude: 77.605));
      await tester.tap(find.byKey(FakeMapView.surface));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PrimaryButton, 'Confirm location'));
      await tester.pumpAndSettle();

      // Too far from the facility: the API's words, under the pin.
      h.http.respond(
        422,
        apiError(
          'VALIDATION_FAILED',
          details: {
            'latitude': ['The gate must be within 1 km of the facility.'],
          },
        ),
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Save gate'));
      await tester.pumpAndSettle();
      expect(
        find.text('The gate must be within 1 km of the facility.'),
        findsOneWidget,
      );

      final gate = {
        'id': 'g1',
        'name': 'Main gate',
        'type': 'entry',
        'latitude': 12.9726,
        'longitude': 77.5956,
        'photo_url': null,
        'sort_order': 0,
      };
      h.http.respond(201, {'data': gate});
      h.http.stubs['$lot/gates'] = {
        'data': [gate],
      };
      await tester.tap(find.widgetWithText(PrimaryButton, 'Save gate'));
      await tester.pumpAndSettle();

      final sent = writes(h).last;
      expect(sent.path, '$lot/gates');
      expect(sent.data, {
        'name': 'Main gate',
        'type': 'entry',
        'latitude': isA<double>(),
        'longitude': isA<double>(),
      });
      expect(find.text('Main gate'), findsOneWidget);
      expect(find.text('Entry'), findsOneWidget);
    });

    Future<void> saveHours(WidgetTester tester) async {
      await tester.tap(find.text('6. Opening hours'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open 24 hours every day'));
      await tester.tap(find.widgetWithText(PrimaryButton, 'Save'));
      await tester.pumpAndSettle();
    }

    testWidgets('saving a step goes straight on to the next one to do', (
      tester,
    ) async {
      final h = await atSetup(
        tester,
        withProgress(steps: {'details': true, 'rates': true}),
      );

      h.http.respond(200, {'data': <String, Object?>{}});
      h.http.stubs[lot] = withProgress(
        steps: {'details': true, 'rates': true, 'hours': true},
      );
      await saveHours(tester);

      expect(writes(h).single.path, '$lot/operating-hours');
      // Not back on the hours, nor the hub: on to Gates, the next to do.
      expect(find.text('No gates yet'), findsOneWidget);
      expect(find.text('Monday'), findsNothing);

      // Back is the set-up, where it stands now.
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Set up your facility'), findsOneWidget);
      expect(find.text('3 of 4 required steps done'), findsOneWidget);
    });

    testWidgets('after the last required step, Review and submit is in view', (
      tester,
    ) async {
      final h = await atSetup(
        tester,
        withProgress(steps: {'details': true, 'rates': true, 'gates': true}),
      );

      h.http.respond(200, {'data': <String, Object?>{}});
      h.http.stubs[lot] = withProgress(
        steps: {'details': true, 'rates': true, 'gates': true, 'hours': true},
        canSubmit: true,
      );
      await saveHours(tester);

      expect(find.text('Set up your facility'), findsOneWidget);
      expect(
        find.widgetWithText(PrimaryButton, 'Submit for approval'),
        findsOneWidget,
      );
      // The summary comes before the steps, not below them.
      final review = tester.getTopLeft(find.text('Review and submit')).dy;
      final firstStep = tester.getTopLeft(find.text('1. Details and address'));
      expect(review, lessThan(firstStep.dy));
    });

    testWidgets('photos are required: three taken, then on to the next step', (
      tester,
    ) async {
      const required = ['details', 'photos', 'hours', 'rates', 'gates'];
      final h = await atSetup(
        tester,
        withProgress(
          steps: {'details': true, 'rates': true, 'gates': true},
          required: required,
        ),
      );
      expect(find.text('Required'), findsNWidgets(5));
      expect(find.textContaining('Still needed: Photos'), findsOne);

      await tester.tap(find.text('3. Photos'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('entrance, the parking area and the signboard'),
        findsWidgets,
      );
      expect(find.widgetWithText(PrimaryButton, 'Back to set-up'), findsOne);

      // The third photo makes the step done: Continue goes on.
      final done = withProgress(
        steps: {'details': true, 'rates': true, 'gates': true, 'photos': true},
        required: required,
      );
      (done['data'] as Map<String, dynamic>)['photos'] = [
        for (final id in ['p1', 'p2', 'p3'])
          {'id': id, 'url': 'https://files.test/$id.jpg'},
      ];
      h.http.respond(201, done);
      h.http.stubs[lot] = done;
      await tester.ensureVisible(find.text('Add a photo'));
      await tester.tap(find.text('Add a photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      expect(writes(h).single.path, '$lot/photos');

      await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Monday'), findsOneWidget, reason: 'opening hours');
    });
  });
}
