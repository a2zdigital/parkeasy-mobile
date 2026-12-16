import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/features/auth/state/registration_role.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/owner/ui/owner_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';
import '../support/owner_onboarding.dart';

void main() {
  Future<void> launch(WidgetTester tester, Harness harness) async {
    await tester.pumpWidget(
      ProviderScope(overrides: harness.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> startRegistration(
    WidgetTester tester,
    Harness harness,
    RegistrationRole role,
  ) async {
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
      isNull,
    );
    final title = role == RegistrationRole.owner ? 'Parking Owner' : 'Customer';
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
      isNotNull,
    );

    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();

    harness.http.respond(202, {
      'data': {'expires_in': 300, 'resend_in': 30},
    });
    await tester.enterText(find.byType(TextField), '9000000001');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Send code'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the code'), findsOneWidget);

    harness.http.respond(200, sessionJson(newUser: true));
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    expect(find.text('Complete your profile'), findsOneWidget);
    expect(harness.tokens.registrationIntent, role.storageValue);
  }

  Future<void> completeCustomerProfile(
    WidgetTester tester,
    Harness harness, {
    required int status,
    required Object response,
  }) async {
    harness.http.respond(status, response);
    await tester.enterText(find.byType(TextField).first, 'Asha Rao');
    await tester.enterText(find.byType(TextField).last, 'asha@example.test');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();
  }

  testWidgets('welcome offers login and registration before role selection', (
    tester,
  ) async {
    final harness = Harness();
    await launch(tester, harness);

    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);

    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Parking Owner'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.textContaining('How would you like to use'), findsOneWidget);
    expect(harness.http.requests, isEmpty);
  });

  testWidgets('customer registration verifies OTP before saving details', (
    tester,
  ) async {
    final harness = Harness();
    await launch(tester, harness);
    await startRegistration(tester, harness, RegistrationRole.customer);

    await completeCustomerProfile(
      tester,
      harness,
      status: 200,
      response: {
        'data': userJson(name: 'Asha Rao', email: 'asha@example.test'),
      },
    );

    expect(find.text('Explore'), findsWidgets);
    expect(harness.tokens.registrationIntent, isNull);
    // Whether the person works a gate is asked in the background.
    expect(
      harness.http.requests
          .map((request) => request.path)
          .where((path) => path != '/gate/facilities')
          .take(3),
      ['/auth/otp/request', '/auth/otp/verify', '/me'],
    );
    final profileRequest = harness.http.requests.singleWhere(
      (request) => request.path == '/me',
    );
    expect(profileRequest.data, {
      'name': 'Asha Rao',
      'email': 'asha@example.test',
    });
  });

  testWidgets('owner registration submits supported application details', (
    tester,
  ) async {
    final harness = Harness();
    await launch(tester, harness);
    await startRegistration(tester, harness, RegistrationRole.owner);

    harness.http
      ..respond(200, {
        'data': userJson(name: 'Asha Rao', email: 'asha@example.test'),
      })
      ..respond(404, {
        'error': {
          'code': 'OWNER_PROFILE_NOT_FOUND',
          'message': 'No owner application.',
        },
      });
    await tester.enterText(find.byType(TextField).first, 'Asha Rao');
    await tester.enterText(find.byType(TextField).last, 'asha@example.test');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
    await tester.pumpAndSettle();

    expect(find.byType(OwnerDetailsScreen), findsOneWidget);
    // The name given a moment ago is already there.
    expect(find.widgetWithText(TextField, 'Asha Rao'), findsOneWidget);
    final session = ProviderScope.containerOf(
      tester.element(find.byType(OwnerDetailsScreen)),
    ).read(sessionControllerProvider);
    expect(session, isA<SignedIn>());
    expect((session as SignedIn).user.isOwner, isFalse);

    await fillOwnerDetails(tester);
    await enterOwnerField(tester, 'Business name (optional)', 'Asha Parking');
    harness.http.respond(200, onboardingJson());
    harness.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    await sendOwnerDetails(tester);

    expect(find.text("We're confirming your details"), findsOneWidget);
    final applied = harness.http.requests.lastWhere((r) => r.method == 'POST');
    expect(applied.path, '/owner/onboarding');
    expect(applied.headers['Idempotency-Key'], isNotEmpty);
    expect(applied.data, {
      'full_name': 'Asha Rao',
      'business_name': 'Asha Parking',
      'pan': 'ABCPE1234F',
      'bank_account': {
        'account_number': '123456789',
        'account_number_confirmation': '123456789',
        'ifsc': 'HDFC0001234',
      },
    });
    expect(harness.tokens.registrationIntent, 'owner');
  });

  testWidgets('existing login does not ask the user to register again', (
    tester,
  ) async {
    final harness = Harness();
    await launch(tester, harness);

    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    harness.http.respond(202, {
      'data': {'expires_in': 300, 'resend_in': 30},
    });
    await tester.enterText(find.byType(TextField), '9000000001');
    await tester.tap(find.widgetWithText(PrimaryButton, 'Send code'));
    await tester.pumpAndSettle();

    harness.http.respond(200, sessionJson());
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();

    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Complete your profile'), findsNothing);
    expect(find.text('Parking Owner'), findsNothing);
    expect(harness.tokens.registrationIntent, isNull);
    expect(harness.http.requests.map((request) => request.path).take(2), [
      '/auth/otp/request',
      '/auth/otp/verify',
    ]);
  });

  testWidgets('failed customer profile save does not finish registration', (
    tester,
  ) async {
    final harness = Harness();
    await launch(tester, harness);
    await startRegistration(tester, harness, RegistrationRole.customer);

    await completeCustomerProfile(
      tester,
      harness,
      status: 503,
      response: {
        'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'Unavailable.'},
      },
    );

    expect(find.text('Complete your profile'), findsOneWidget);
    expect(
      find.text('Something went wrong on our side. Try again in a moment.'),
      findsOneWidget,
    );
    expect(harness.tokens.registrationIntent, 'customer');
  });

  testWidgets(
    'failed owner application stays retryable without false success',
    (tester) async {
      final harness = Harness();
      await launch(tester, harness);
      await startRegistration(tester, harness, RegistrationRole.owner);

      harness.http
        ..respond(200, {'data': userJson(name: 'Asha Rao')})
        ..respond(404, {
          'error': {'code': 'OWNER_PROFILE_NOT_FOUND', 'message': 'Not found.'},
        });
      await tester.enterText(find.byType(TextField).first, 'Asha Rao');
      await tester.tap(find.widgetWithText(PrimaryButton, 'Continue'));
      await tester.pumpAndSettle();

      await fillOwnerDetails(tester);
      harness.http.respond(503, {
        'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'Unavailable.'},
      });
      await sendOwnerDetails(tester);
      final first = harness.http.requests.lastWhere((r) => r.method == 'POST');

      expect(find.text('Your details'), findsOneWidget);
      expect(
        find.text('Something went wrong on our side. Try again in a moment.'),
        findsOneWidget,
      );
      expect(find.text("We're confirming your details"), findsNothing);

      // Sent again: the same attempt, so the same key.
      harness.http.respond(503, {
        'error': {'code': 'SERVICE_UNAVAILABLE', 'message': 'Unavailable.'},
      });
      await sendOwnerDetails(tester);
      final second = harness.http.requests.lastWhere((r) => r.method == 'POST');
      expect(
        second.headers['Idempotency-Key'],
        first.headers['Idempotency-Key'],
      );
      expect(harness.tokens.registrationIntent, 'owner');
    },
  );

  testWidgets(
    'owner onboarding resumes from saved intent and backend profile',
    (tester) async {
      final harness = Harness(token: validToken())
        ..tokens.registrationIntent = 'owner'
        ..http.respond(200, {'data': userJson()})
        ..http.stubs['/owner/application'] = {
          'data': {
            'id': '01M4JQSZSNAVTVCMS8A7AJ0OWNR',
            'business_name': 'Asha Parking',
            'contact_phone': '+919000000001',
            'verification_status': 'pending',
            'rejection_reason': null,
            'verified_at': null,
            'created_at': '2026-10-10T10:00:00Z',
          },
        };
      await launch(tester, harness);

      expect(find.text('Your details'), findsOneWidget);
      expect(find.textContaining('We have your details'), findsOneWidget);
      expect(find.text('Log in'), findsNothing);
      expect(harness.tokens.registrationIntent, 'owner');
    },
  );
}
