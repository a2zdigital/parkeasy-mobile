import 'package:app/app/routes.dart';
import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/auth/data/models/user.dart';
import 'package:app/features/auth/state/registration_role.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/harness.dart';

void main() {
  final complete = SignedIn(User.fromJson(userJson()));
  final incomplete = SignedIn(
    User.fromJson(userJson(name: null, complete: false)),
  );
  const signedOut = SignedOut();

  const everywhere = [
    Routes.startUp,
    Routes.launch,
    Routes.phone,
    Routes.code,
    Routes.registrationRole,
    Routes.registrationPhone,
    Routes.completeProfile,
    Routes.explore,
    Routes.bookings,
    Routes.activity,
    Routes.profile,
    Routes.owner,
    Routes.ownerBookings,
    Routes.ownerFacilities,
    Routes.ownerEarnings,
    Routes.ownerActivity,
    Routes.ownerProfile,
    Routes.ownerProfileEdit,
  ];

  test('until the session is known, everything waits on start-up', () {
    const failed = SessionRestoreFailed(
      ApiException(code: ApiErrorCode.network),
    );
    for (final session in [const SessionUnknown(), failed]) {
      for (final location in everywhere) {
        expect(
          Routes.redirect(session, location),
          location == Routes.startUp ? isNull : Routes.startUp,
          reason: '$session at $location',
        );
      }
    }
  });

  test('the privacy policy and terms open in every known session', () {
    final owner = SignedIn(
      User.fromJson(userJson(roles: ['customer', 'owner'])),
    );
    final applying = SignedIn(
      User.fromJson(userJson()),
      registrationRole: RegistrationRole.owner,
    );
    for (final session in [signedOut, complete, incomplete, owner, applying]) {
      for (final location in [Routes.privacyPolicy, Routes.termsConditions]) {
        expect(Routes.redirect(session, location), isNull, reason: '$session');
      }
    }
  });

  test('signed out: sign-in screens and guest browsing are reachable', () {
    for (final location in [
      Routes.launch,
      Routes.phone,
      Routes.code,
      Routes.registrationRole,
      Routes.registrationPhone,
      Routes.explore,
      Routes.parkingLot('01M4JQSZSNAVTVCMS8A7AJ0WJ9'),
    ]) {
      expect(Routes.redirect(signedOut, location), isNull, reason: location);
    }
    for (final location in [
      Routes.startUp,
      Routes.completeProfile,
      Routes.chooseVehicle('01M4JQSZSNAVTVCMS8A7AJ0WJ9'),
      Routes.chooseTime('01M4JQSZSNAVTVCMS8A7AJ0WJ9'),
      Routes.review('01M4JQSZSNAVTVCMS8A7AJ0WJ9'),
      Routes.bookings,
      Routes.activity,
      Routes.profile,
    ]) {
      expect(
        Routes.redirect(signedOut, location),
        Routes.launch,
        reason: location,
      );
    }
  });

  test('after signing in, a guest returns to what they were booking', () {
    final lot = Routes.chooseTime('01M4JQSZSNAVTVCMS8A7AJ0WJ9');
    for (final from in [
      Routes.code,
      Routes.launch,
      Routes.startUp,
      Routes.explore,
    ]) {
      expect(Routes.redirect(complete, from, returnTo: lot), lot);
    }
    // Only customer places are returned to.
    expect(
      Routes.redirect(complete, Routes.code, returnTo: Routes.ownerEarnings),
      Routes.explore,
    );
    expect(Routes.redirect(complete, Routes.code), Routes.explore);
  });

  test('a new user must finish their profile before anything else', () {
    for (final location in everywhere) {
      expect(
        Routes.redirect(incomplete, location),
        location == Routes.completeProfile ? isNull : Routes.completeProfile,
        reason: location,
      );
    }
  });

  test(
    'owner registration resumes at the application after profile completion',
    () {
      final ownerRegistration = SignedIn(
        User.fromJson(userJson()),
        registrationRole: RegistrationRole.owner,
      );
      expect(Routes.redirect(ownerRegistration, Routes.explore), Routes.owner);
      expect(Routes.redirect(ownerRegistration, Routes.owner), isNull);
    },
  );

  test('incomplete owner registration resumes at profile completion', () {
    final ownerRegistration = SignedIn(
      User.fromJson(userJson(name: null, complete: false)),
      registrationRole: RegistrationRole.owner,
    );
    expect(
      Routes.redirect(ownerRegistration, Routes.explore),
      Routes.completeProfile,
    );
    expect(Routes.redirect(ownerRegistration, Routes.completeProfile), isNull);
  });

  test('signed in: the app is open and the sign-in screens are not', () {
    for (final location in [
      Routes.explore,
      Routes.bookings,
      Routes.activity,
      Routes.profile,
    ]) {
      expect(Routes.redirect(complete, location), isNull, reason: location);
    }
    for (final location in [
      Routes.startUp,
      Routes.launch,
      Routes.phone,
      Routes.code,
      Routes.registrationRole,
      Routes.registrationPhone,
      Routes.completeProfile,
    ]) {
      expect(
        Routes.redirect(complete, location),
        Routes.explore,
        reason: location,
      );
    }
  });

  test('owner-only routes require the backend-granted owner role', () {
    final customer = SignedIn(User.fromJson(userJson()));
    final owner = SignedIn(
      User.fromJson(userJson(roles: const ['customer', 'owner'])),
    );

    // The application page is open to anyone signed in; the modules are not.
    expect(Routes.redirect(customer, Routes.owner), isNull);
    expect(Routes.redirect(customer, Routes.ownerBookings), Routes.explore);
    expect(Routes.redirect(customer, Routes.ownerFacilities), Routes.explore);
    expect(Routes.redirect(customer, Routes.ownerEarnings), Routes.explore);
    expect(Routes.redirect(customer, Routes.ownerActivity), Routes.explore);
    expect(Routes.redirect(customer, Routes.ownerProfile), Routes.explore);
    expect(Routes.redirect(owner, Routes.ownerBookings), isNull);
    expect(Routes.redirect(owner, Routes.ownerFacilities), isNull);
    expect(Routes.redirect(owner, Routes.ownerEarnings), isNull);
    expect(Routes.redirect(owner, Routes.ownerActivity), isNull);
    expect(Routes.redirect(owner, Routes.ownerProfile), isNull);
    expect(Routes.redirect(owner, Routes.explore), Routes.ownerBookings);
    expect(Routes.redirect(owner, Routes.startUp), Routes.ownerBookings);
  });

  test(
    'gate mode: attendants and owners who chose it get only the gate area',
    () {
      final owner = SignedIn(
        User.fromJson(userJson(roles: const ['customer', 'owner'])),
      );
      const gateTabs = [
        Routes.gate,
        Routes.gateInside,
        Routes.gateArriving,
        Routes.gateProfile,
        Routes.gateProfileHelp,
      ];

      // An attendant in gate mode: the gate tabs, and nothing customer.
      for (final location in gateTabs) {
        expect(
          Routes.redirect(complete, location, gateMode: true),
          isNull,
          reason: location,
        );
      }
      for (final location in [
        Routes.startUp,
        Routes.code,
        Routes.explore,
        Routes.bookings,
        Routes.activity,
        Routes.profile,
        Routes.vehicles,
        Routes.ownerBookings,
      ]) {
        expect(
          Routes.redirect(complete, location, gateMode: true),
          Routes.gate,
          reason: location,
        );
      }
      // A customer (or an attendant who chose the customer app).
      for (final location in gateTabs) {
        expect(
          Routes.redirect(complete, location),
          Routes.explore,
          reason: location,
        );
      }
      // An owner who switched to gate mode gets only the gate area; out of
      // it, the gate's pages go back to the owner area.
      expect(Routes.redirect(owner, Routes.gate, gateMode: true), isNull);
      expect(
        Routes.redirect(owner, Routes.ownerBookings, gateMode: true),
        Routes.gate,
      );
      expect(Routes.redirect(owner, Routes.gate), Routes.ownerBookings);
      // Not known yet: wait on start-up rather than flash Explore.
      expect(Routes.redirect(complete, Routes.startUp, gateMode: null), isNull);
      expect(
        Routes.redirect(complete, Routes.code, gateMode: null),
        Routes.startUp,
      );
      expect(
        Routes.redirect(complete, Routes.gate, gateMode: null),
        Routes.startUp,
      );
    },
  );

  test('pending owner intent opens application but never owner modules', () {
    final pending = SignedIn(
      User.fromJson(userJson()),
      registrationRole: RegistrationRole.owner,
    );
    expect(Routes.redirect(pending, Routes.explore), Routes.owner);
    expect(Routes.redirect(pending, Routes.owner), isNull);
    expect(Routes.redirect(pending, Routes.ownerBookings), Routes.owner);
    expect(Routes.redirect(pending, Routes.ownerFacilities), Routes.owner);
    // The wait for approval is the applicant's too, never a facility page.
    expect(Routes.redirect(pending, Routes.ownerWaiting), isNull);
    expect(Routes.redirect(pending, Routes.ownerFacilityNew), Routes.owner);
  });

  test('approval while waiting goes straight to Add facility', () {
    final owner = SignedIn(
      User.fromJson(userJson(roles: const ['customer', 'owner'])),
      registrationRole: RegistrationRole.owner,
    );
    expect(
      Routes.redirect(owner, Routes.ownerWaiting),
      Routes.ownerFacilityNew,
    );
    expect(Routes.redirect(owner, Routes.ownerFacilityNew), isNull);
    expect(
      Routes.redirect(owner, Routes.ownerFacilitySetup(facilityId)),
      isNull,
    );
  });

  test('unknown or missing role is treated as customer, never owner', () {
    for (final roles in [
      const <String>[],
      const ['future_role'],
    ]) {
      final session = SignedIn(User.fromJson(userJson(roles: roles)));
      expect(Routes.redirect(session, Routes.explore), isNull);
      expect(Routes.redirect(session, Routes.ownerBookings), Routes.explore);
    }
  });

  test('vehicles are for customers; the bank account for applicants too', () {
    final owner = SignedIn(
      User.fromJson(userJson(roles: ['customer', 'owner'])),
    );
    final applying = SignedIn(
      User.fromJson(userJson()),
      registrationRole: RegistrationRole.owner,
    );

    expect(Routes.redirect(complete, Routes.vehicles), isNull);
    expect(Routes.redirect(complete, Routes.vehiclesAdd), isNull);
    expect(Routes.redirect(signedOut, Routes.vehicles), Routes.launch);

    expect(Routes.redirect(owner, Routes.ownerBankAccount), isNull);
    expect(Routes.redirect(applying, Routes.ownerBankAccount), isNull);
    // A customer who applied from Profile can give it from the application.
    expect(Routes.redirect(complete, Routes.ownerBankAccount), isNull);
    expect(Routes.redirect(signedOut, Routes.ownerBankAccount), Routes.launch);
  });
}
