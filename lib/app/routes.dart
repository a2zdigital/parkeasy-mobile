import 'package:app/features/auth/state/registration_role.dart';
import 'package:app/features/auth/state/session_state.dart';

/// Every location in the app. Screens navigate by these, never by typing
/// a path or importing another feature's screen.
abstract final class Routes {
  static const String startUp = '/';
  static const String launch = '/welcome';
  static const String phone = '/sign-in/phone';
  static const String code = '/sign-in/code';

  /// A gate guard signs in with a Guard ID and PIN, starting their duty.
  static const String guardSignIn = '/sign-in/guard';
  static const String registrationRole = '/register/role';
  static const String registrationPhone = '/register/phone';
  static const String completeProfile = '/complete-profile';
  static const String explore = '/explore';
  static const String bookings = '/bookings';
  static const String activity = '/activity';
  static const String profile = '/profile';
  static const String profileEdit = '$profile/edit';
  static const String profileHelp = '$profile/help';

  /// Everything the person has given the app, read-only.
  static const String profileDetails = '$profile/details';

  /// Gate mode: the attendant's own area, for someone an owner made a gate
  /// attendant (and who is not an owner). Its tabs: the gate itself (scan,
  /// check in and out), the vehicles inside, the bookings arriving, and a
  /// short profile.
  static const String gate = '/gate/scan';
  static const String gateInside = '/gate/inside';
  static const String gateArriving = '/gate/arriving';
  static const String gateProfile = '/gate/profile';
  static const String gateProfileHelp = '$gateProfile/help';

  /// A location in gate mode.
  static bool isGateRoute(String location) => location.startsWith('/gate/');

  /// The customer's vehicles, and adding one. Adding closes with the saved
  /// vehicle, so the screen that opened it can choose it.
  static const String vehicles = '/vehicles';
  static const String vehiclesAdd = '$vehicles/add';

  /// The profile name, edited from "Is this your vehicle?" so the RC owner's
  /// name can match it. Outside the tabs, so it opens over any screen.
  static const String vehiclesProfileName = '$vehicles/your-name';

  /// "Is this your vehicle?" for one vehicle; closes with true once
  /// answered. Opened from booking review.
  static String vehicleConfirm(String id) => '$vehicles/$id/confirm';

  /// A facility's details. The ID is the public, opaque one.
  static String parkingLot(String id) => '$explore/lots/$id';

  /// The first step of booking at a facility: which vehicle. Its type
  /// decides the spaces and the price.
  static String chooseVehicle(String id) => '${parkingLot(id)}/vehicle';

  /// Choosing a window at a facility for the chosen vehicle, which travels
  /// in memory.
  static String chooseTime(String id) => '${parkingLot(id)}/time';

  /// Reviewing the choice before booking. The choice travels in memory.
  static String review(String id) => '${chooseTime(id)}/review';

  /// One of the customer's bookings.
  static String booking(String id) => '$bookings/$id';

  /// The way to a booking's facility on a map, full screen over the tabs.
  static String getThere(String id) => '/get-there/$id';

  /// Paying for a booking online.
  static String pay(String id) => '${booking(id)}/pay';

  /// The privacy policy and the terms, open to everyone, signed in or not.
  static const String privacyPolicy = '/legal/privacy_policy';
  static const String termsConditions = '/legal/terms_conditions';

  /// The way into the owner area: the one owner-details screen.
  static const String owner = '/owner';

  /// "We're confirming your details": an applicant waits here for approval,
  /// which opens Add facility by itself.
  static const String ownerWaiting = '/owner/waiting';
  static const String ownerBookings = '/owner/bookings';
  static const String ownerFacilities = '/owner/facilities';
  static const String ownerEarnings = '/owner/earnings';

  /// One of the owner's payouts, from the earnings tab or a notification.
  static String ownerPayout(String id) => '$ownerEarnings/payouts/$id';
  static const String ownerActivity = '/owner/activity';
  static const String ownerProfile = '/owner/profile';
  static const String ownerProfileEdit = '$ownerProfile/edit';
  static const String ownerProfileHelp = '$ownerProfile/help';
  static const String ownerProfileDocuments = '$ownerProfile/documents';
  static const String ownerProfileGst = '$ownerProfile/gst';
  static const String ownerProfileDetails = '$ownerProfile/details';

  /// The owner's gate guards: Guard IDs and PINs, access, duty log.
  static const String ownerGuards = '$ownerProfile/guards';
  static String ownerGuard(String id) => '$ownerGuards/$id';

  /// The bank account the owner is paid to. Open to applicants too, from
  /// the application page, as well as to owners.
  static const String ownerBankAccount = '/owner/bank-account';

  /// The UPI ID the owner can be paid to, beside the bank account.
  static const String ownerUpiId = '/owner/upi-id';

  /// GST registrations, optional, from the application page.
  static const String ownerGst = '/owner/gst';

  /// Pages of the owner sign-up that an applicant may open.
  static bool _isApplicantPage(String location) =>
      location == owner ||
      location == ownerWaiting ||
      location == ownerBankAccount ||
      location == ownerGst;

  static const String ownerFacilityNew = '$ownerFacilities/new';

  /// One of the owner's facilities, with everything that sets it up.
  static String ownerFacility(String id) => '$ownerFacilities/$id';
  static String ownerFacilityEdit(String id) => '${ownerFacility(id)}/edit';
  static String ownerFacilityHours(String id) => '${ownerFacility(id)}/hours';

  /// The guided set-up of a facility, step by step, and its steps that
  /// have no screen elsewhere.
  /// With [continueNext] the hub opens the first step still to do at
  /// once, as after creating a facility.
  static String ownerFacilitySetup(String id, {bool continueNext = false}) =>
      '${ownerFacility(id)}/setup${continueNext ? '?next=1' : ''}';
  static String ownerFacilityPhotos(String id) => '${ownerFacility(id)}/photos';
  static String ownerFacilityRates(String id) => '${ownerFacility(id)}/rates';
  static String ownerFacilityGates(String id) => '${ownerFacility(id)}/gates';

  /// Adding a gate, or editing one when [gateId] is given.
  static String ownerFacilityGate(String id, {String? gateId}) =>
      '${ownerFacilityGates(id)}/${gateId ?? 'new'}';

  /// Adding spaces for a vehicle type, or editing a pool when [poolId] is
  /// given.
  static String ownerFacilityPool(String id, {String? poolId}) =>
      '${ownerFacility(id)}/pools/${poolId ?? 'new'}';

  /// A booking at one of the owner's facilities.
  static String ownerBooking(String id) => '$ownerBookings/$id';

  /// Gate check-in by the customer's code, opened from that booking.
  static String ownerBookingCheckOut(String id) =>
      '${ownerBookingCheckIn(id)}?out=1';
  static String ownerBookingCheckIn(String id) =>
      '${ownerBooking(id)}/check-in';

  /// A numbered pool's bays.
  static String ownerPoolSpaces(String facilityId, String poolId) =>
      '${ownerFacilityPool(facilityId, poolId: poolId)}/spaces';

  static const Set<String> _signedOut = {
    launch,
    phone,
    code,
    guardSignIn,
    registrationRole,
    registrationPhone,
  };

  /// Pages anyone may read, in any session: the legal documents.
  static bool isPublic(String location) =>
      location == privacyPolicy || location == termsConditions;

  /// What a guest may see without an account: search and a facility's
  /// public details. Choosing a time, booking and everything personal
  /// needs sign-in.
  static bool isGuestBrowsable(String location) =>
      location == explore ||
      RegExp(r'^/explore/lots/[^/]+$').hasMatch(location);

  /// A customer location worth returning to after signing in.
  static bool isReturnable(String location) =>
      location.startsWith(explore) ||
      location.startsWith(bookings) ||
      location.startsWith(activity) ||
      location.startsWith(profile);

  /// Where the session allows the user to be. Returns the location to go
  /// to instead of [location], or null to stay.
  ///
  /// [returnTo] is where a guest was going when they were asked to sign
  /// in; a signed-in customer arriving from the sign-in screens goes there.
  ///
  /// A pure function of its inputs, so the whole access policy of the app
  /// is tested without building a widget.
  ///
  /// [gateMode] says whether a signed-in person is in gate mode: true for
  /// an attendant (unless they chose the customer app) and for an owner who
  /// switched to it, false otherwise, and null while it is still being found out
  /// (the app then waits on the start-up screen rather than flash the
  /// customer area).
  static String? redirect(
    SessionState session,
    String location, {
    String? returnTo,
    bool? gateMode = false,
  }) {
    switch (session) {
      case SessionUnknown() || SessionRestoreFailed():
        return location == startUp ? null : startUp;

      case SignedOut():
        return _signedOut.contains(location) ||
                isGuestBrowsable(location) ||
                isPublic(location)
            ? null
            : launch;

      case SignedIn(:final user, :final registrationRole):
        if (isPublic(location)) return null;
        if (!user.isProfileComplete) {
          return location == completeProfile ? null : completeProfile;
        }

        if (user.isOwner) {
          // Gate mode, switched on from Profile: only the gate's screens.
          if (gateMode ?? false) {
            return isGateRoute(location) ? null : gate;
          }
          if (isGateRoute(location)) return ownerBookings;
          if (location == owner) return ownerBookings;
          // Approved while waiting: straight on to the first facility.
          if (location == ownerWaiting) return ownerFacilityNew;
          if (_isOwnerRoute(location) ||
              location == ownerProfile ||
              location == ownerProfileEdit) {
            return null;
          }
          return ownerBookings;
        }

        if (registrationRole == RegistrationRole.owner) {
          return _isApplicantPage(location) ? null : owner;
        }

        // Gate mode: the attendant's own area and nothing of the
        // customer's (no Explore, booking or Activity).
        if (gateMode ?? false) {
          return isGateRoute(location) ? null : gate;
        }
        if (isGateRoute(location)) {
          return gateMode == null ? startUp : explore;
        }

        // The application page itself is open to anyone signed in (anyone
        // may apply, and an applicant comes back to see it); the owner
        // modules behind it need the owner role.
        if (_isOwnerRoute(location) && !_isApplicantPage(location)) {
          return explore;
        }
        final isOutside =
            location == startUp ||
            location == completeProfile ||
            _signedOut.contains(location);
        // Not known yet whether this is an attendant: wait where the app
        // starts instead of opening the customer area.
        if (gateMode == null && (isOutside || returnTo != null)) {
          return location == startUp ? null : startUp;
        }
        // Back to what a guest was doing when sign-in was needed; the
        // router forgets it once used.
        if (returnTo != null &&
            isReturnable(returnTo) &&
            location != returnTo) {
          return returnTo;
        }
        return isOutside ? explore : null;
    }
  }

  static bool _isOwnerRoute(String location) =>
      location == owner || location.startsWith('$owner/');
}
