import 'package:app/app/routes.dart';
import 'package:app/app/tab_shell.dart';
import 'package:app/core/widgets/brand_chrome.dart';
import 'package:app/features/auth/state/phone_sign_in_notifier.dart';
import 'package:app/features/auth/state/registration_role.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/auth/state/session_state.dart';
import 'package:app/features/auth/ui/guard_sign_in_screen.dart';
import 'package:app/features/auth/ui/launch_screen.dart';
import 'package:app/features/auth/ui/otp_screen.dart';
import 'package:app/features/auth/ui/phone_screen.dart';
import 'package:app/features/auth/ui/registration_role_screen.dart';
import 'package:app/features/auth/ui/start_up_screen.dart';
import 'package:app/features/booking/state/booking_draft.dart';
import 'package:app/features/booking/ui/booking_details_screen.dart';
import 'package:app/features/booking/ui/bookings_screen.dart';
import 'package:app/features/booking/ui/choose_time_screen.dart';
import 'package:app/features/booking/ui/choose_vehicle_screen.dart';
import 'package:app/features/booking/ui/get_there_screen.dart';
import 'package:app/features/booking/ui/review_screen.dart';
import 'package:app/features/gate/state/gate_mode.dart';
import 'package:app/features/gate/ui/gate_arriving_screen.dart';
import 'package:app/features/gate/ui/gate_home_screen.dart';
import 'package:app/features/gate/ui/gate_inside_screen.dart';
import 'package:app/features/gate/ui/gate_profile_screen.dart';
import 'package:app/features/notifications/ui/activity_screen.dart';
import 'package:app/features/owner/data/models/owner_onboarding.dart';
import 'package:app/features/owner/ui/bank_account_screen.dart';
import 'package:app/features/owner/ui/facility_form_screen.dart';
import 'package:app/features/owner/ui/facility_gates_screen.dart';
import 'package:app/features/owner/ui/facility_screen.dart';
import 'package:app/features/owner/ui/facility_setup_screen.dart';
import 'package:app/features/owner/ui/guards_screen.dart';
import 'package:app/features/owner/ui/hours_form_screen.dart';
import 'package:app/features/owner/ui/owner_booking_screen.dart';
import 'package:app/features/owner/ui/owner_bookings_screen.dart';
import 'package:app/features/owner/ui/owner_check_in_screen.dart';
import 'package:app/features/owner/ui/owner_details_screen.dart';
import 'package:app/features/owner/ui/owner_documents_screen.dart';
import 'package:app/features/owner/ui/owner_earnings_screen.dart';
import 'package:app/features/owner/ui/owner_facilities_screen.dart';
import 'package:app/features/owner/ui/owner_gst_screen.dart';
import 'package:app/features/owner/ui/owner_waiting_screen.dart';
import 'package:app/features/owner/ui/payout_screen.dart';
import 'package:app/features/owner/ui/pool_form_screen.dart';
import 'package:app/features/owner/ui/pool_spaces_screen.dart';
import 'package:app/features/owner/ui/upi_id_screen.dart';
import 'package:app/features/parking_lot/ui/parking_lot_screen.dart';
import 'package:app/features/payment/ui/payment_screen.dart';
import 'package:app/features/profile/ui/complete_profile_screen.dart';
import 'package:app/features/profile/ui/edit_profile_screen.dart';
import 'package:app/features/profile/ui/my_details_screen.dart';
import 'package:app/features/profile/ui/profile_screen.dart';
import 'package:app/features/search/ui/explore_screen.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:app/features/support/ui/help_screen.dart';
import 'package:app/features/support/ui/legal_screen.dart';
import 'package:app/features/support/ui/new_ticket_screen.dart';
import 'package:app/features/support/ui/ticket_screen.dart';
import 'package:app/features/vehicles/data/models/vehicle.dart';
import 'package:app/features/vehicles/ui/add_vehicle_screen.dart';
import 'package:app/features/vehicles/ui/my_vehicles_screen.dart';
import 'package:app/features/vehicles/ui/vehicle_trust.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

final routerProvider = Provider<GoRouter>((ref) {
  // Re-runs the redirect whenever the session changes, so signing in,
  // signing out and an expired token all move the user by themselves.
  final sessionChanged = ValueNotifier<SessionState>(
    ref.read(sessionControllerProvider),
  );
  ref
    ..listen(sessionControllerProvider, (previous, next) {
      final routingChanged = switch ((previous, next)) {
        (
          SignedIn(user: final a, registrationRole: final roleA),
          SignedIn(user: final b, registrationRole: final roleB),
        ) =>
          a.isProfileComplete != b.isProfileComplete ||
              !listEquals(a.roles, b.roles) ||
              roleA != roleB,
        _ => previous?.runtimeType != next.runtimeType,
      };
      if (routingChanged) {
        sessionChanged.value = next;
      }
    })
    ..onDispose(sessionChanged.dispose);

  // Whether an attendant opens into gate mode, read live in the redirect:
  // found out after sign-in (their facilities) and changed by "Use the
  // customer app". The router is asked again only once it is known, so a
  // navigation in flight is never re-run from a stale location.
  final gateModeChanged = ValueNotifier<int>(0);
  ref
    ..listen(gateModeProvider, (previous, next) {
      if (next != null && next != previous) gateModeChanged.value++;
    })
    ..onDispose(gateModeChanged.dispose);

  // Where a guest was going when sign-in was needed; used once.
  String? returnTo;

  final router = GoRouter(
    initialLocation: Routes.startUp,
    refreshListenable: Listenable.merge([sessionChanged, gateModeChanged]),
    redirect: (context, state) {
      final session = sessionChanged.value;
      final location = state.matchedLocation;
      final gateMode = ref.read(gateModeProvider);
      final target = Routes.redirect(
        session,
        location,
        returnTo: returnTo,
        gateMode: gateMode,
      );
      if (session is SignedOut &&
          target == Routes.launch &&
          Routes.isReturnable(location)) {
        // A guest tried to book or open something personal: remember it.
        returnTo = location;
      } else if (session is SignedIn &&
          (target == returnTo || session.user.isOwner || (gateMode ?? false))) {
        returnTo = null;
      }
      return target;
    },
    routes: [
      GoRoute(
        path: Routes.startUp,
        builder: (context, state) => const StartUpScreen(),
      ),
      GoRoute(
        path: Routes.launch,
        builder: (context, state) => const LaunchScreen(),
      ),
      GoRoute(
        path: Routes.phone,
        builder: (context, state) => const PhoneScreen(),
      ),
      GoRoute(
        path: Routes.guardSignIn,
        builder: (context, state) => const GuardSignInScreen(),
      ),
      GoRoute(
        path: Routes.registrationRole,
        builder: (context, state) => const RegistrationRoleScreen(),
      ),
      GoRoute(
        path: Routes.registrationPhone,
        redirect: (context, state) =>
            state.extra is RegistrationRole ? null : Routes.registrationRole,
        builder: (context, state) =>
            PhoneScreen(registrationRole: state.extra! as RegistrationRole),
      ),
      GoRoute(
        path: Routes.code,
        // The phone number travels in memory, never in the location.
        redirect: (context, state) =>
            state.extra is CodeSent ? null : Routes.phone,
        // A refresh while leaving (signed in, gate mode being found out)
        // can rebuild the page without its extra for one frame.
        builder: (context, state) => switch (state.extra) {
          final CodeSent sent => OtpScreen(sent: sent),
          _ => const SizedBox.shrink(),
        },
      ),
      GoRoute(
        path: Routes.privacyPolicy,
        builder: (context, state) =>
            const LegalScreen(kind: LegalKind.privacyPolicy),
      ),
      GoRoute(
        path: Routes.termsConditions,
        builder: (context, state) =>
            const LegalScreen(kind: LegalKind.termsConditions),
      ),
      GoRoute(
        path: Routes.completeProfile,
        builder: (context, state) => const CompleteProfileScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            CustomerShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.explore,
                builder: (context, state) => const ExploreScreen(),
                routes: [
                  GoRoute(
                    path: 'lots/:id',
                    builder: (context, state) =>
                        ParkingLotScreen(id: state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'vehicle',
                        builder: (context, state) => ChooseVehicleScreen(
                          lotId: state.pathParameters['id']!,
                        ),
                      ),
                      GoRoute(
                        path: 'time',
                        // The vehicle is chosen first; without it, choose it.
                        redirect: (context, state) =>
                            state.extra is Vehicle ||
                                state.extra is BookingDraft
                            ? null
                            : Routes.chooseVehicle(state.pathParameters['id']!),
                        builder: (context, state) => ChooseTimeScreen(
                          lotId: state.pathParameters['id']!,
                          vehicle: switch (state.extra) {
                            final BookingDraft draft => draft.vehicle,
                            final extra => extra! as Vehicle,
                          },
                        ),
                        routes: [
                          GoRoute(
                            path: 'review',
                            // Without the choice there is nothing to review.
                            redirect: (context, state) =>
                                state.extra is BookingDraft
                                ? null
                                : Routes.chooseVehicle(
                                    state.pathParameters['id']!,
                                  ),
                            builder: (context, state) => ReviewScreen(
                              draft: state.extra! as BookingDraft,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.bookings,
                builder: (context, state) => const BookingsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        BookingDetailsScreen(id: state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'pay',
                        builder: (context, state) => PaymentScreen(
                          bookingId: state.pathParameters['id']!,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.activity,
                builder: (context, state) => const ActivityScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.profile,
                builder: (context, state) => const ProfileScreen(),
                routes: [
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) => const EditProfileScreen(),
                  ),
                  GoRoute(
                    path: 'details',
                    builder: (context, state) => const MyDetailsScreen(),
                  ),
                  GoRoute(
                    path: 'help',
                    builder: (context, state) => const HelpScreen(),
                    routes: [
                      GoRoute(
                        path: 'new',
                        builder: (context, state) => const NewTicketScreen(),
                      ),
                      GoRoute(
                        path: ':ticketId',
                        builder: (context, state) =>
                            TicketScreen(id: state.pathParameters['ticketId']!),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      // Gate mode, for gate attendants (Routes.isGateRoute).
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AttendantShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.gate,
                builder: (context, state) => const GateHomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.gateInside,
                builder: (context, state) => const GateInsideScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.gateArriving,
                builder: (context, state) => const GateArrivingScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.gateProfile,
                builder: (context, state) => const GateProfileScreen(),
                routes: [
                  GoRoute(
                    path: 'help',
                    builder: (context, state) => const HelpScreen(),
                    routes: [
                      GoRoute(
                        path: 'new',
                        builder: (context, state) => const NewTicketScreen(),
                      ),
                      GoRoute(
                        path: ':ticketId',
                        builder: (context, state) =>
                            TicketScreen(id: state.pathParameters['ticketId']!),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      // Full screen over the tabs: the map to a booking's facility, opened
      // from the booking and from the card on Explore.
      GoRoute(
        path: '/get-there/:id',
        builder: (context, state) =>
            GetThereScreen(bookingId: state.pathParameters['id']!),
      ),
      // Outside the tabs: opened from Profile and from booking review.
      GoRoute(
        path: Routes.vehicles,
        builder: (context, state) => const MyVehiclesScreen(),
        routes: [
          GoRoute(
            path: 'add',
            builder: (context, state) => const AddVehicleScreen(),
          ),
          GoRoute(
            path: 'your-name',
            builder: (context, state) => const EditProfileScreen(),
          ),
          GoRoute(
            path: ':id/confirm',
            builder: (context, state) =>
                VehicleConfirmScreen(vehicleId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(
        path: Routes.owner,
        builder: (context, state) =>
            const BrandChrome(child: OwnerDetailsScreen()),
      ),
      GoRoute(
        path: Routes.ownerWaiting,
        builder: (context, state) => BrandChrome(
          child: OwnerWaitingScreen(
            results: state.extra is List<OnboardingFieldResult>
                ? state.extra! as List<OnboardingFieldResult>
                : const [],
          ),
        ),
      ),
      // Outside the owner tabs, so an applicant can give it too.
      GoRoute(
        path: Routes.ownerBankAccount,
        builder: (context, state) => const BankAccountScreen(),
      ),
      GoRoute(
        path: Routes.ownerUpiId,
        builder: (context, state) => const UpiIdScreen(),
      ),
      GoRoute(
        path: Routes.ownerGst,
        builder: (context, state) => const OwnerGstScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            OwnerShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.ownerBookings,
                builder: (context, state) => const OwnerBookingsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        OwnerBookingScreen(id: state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'check-in',
                        builder: (context, state) => OwnerCheckInScreen(
                          bookingId: state.pathParameters['id'],
                          checkOut: state.uri.queryParameters['out'] == '1',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.ownerFacilities,
                builder: (context, state) => const OwnerFacilitiesScreen(),
                routes: [
                  // Before ':id', so "new" is not read as an ID.
                  GoRoute(
                    path: 'new',
                    builder: (context, state) => const FacilityFormScreen(),
                  ),
                  GoRoute(
                    path: ':id',
                    builder: (context, state) =>
                        FacilityScreen(id: state.pathParameters['id']!),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        builder: (context, state) => FacilityFormScreen(
                          facilityId: state.pathParameters['id'],
                        ),
                      ),
                      GoRoute(
                        path: 'setup',
                        builder: (context, state) => FacilitySetupScreen(
                          id: state.pathParameters['id']!,
                          continueNext:
                              state.uri.queryParameters['next'] == '1',
                        ),
                      ),
                      GoRoute(
                        path: 'photos',
                        builder: (context, state) => FacilityPhotosScreen(
                          id: state.pathParameters['id']!,
                        ),
                      ),
                      GoRoute(
                        path: 'rates',
                        builder: (context, state) => FacilityRatesScreen(
                          id: state.pathParameters['id']!,
                        ),
                      ),
                      GoRoute(
                        path: 'gates',
                        builder: (context, state) => FacilityGatesScreen(
                          id: state.pathParameters['id']!,
                        ),
                        routes: [
                          GoRoute(
                            path: ':gateId',
                            builder: (context, state) {
                              final gateId = state.pathParameters['gateId'];
                              return GateFormScreen(
                                facilityId: state.pathParameters['id']!,
                                gateId: gateId == 'new' ? null : gateId,
                              );
                            },
                          ),
                        ],
                      ),
                      GoRoute(
                        path: 'hours',
                        builder: (context, state) => HoursFormScreen(
                          facilityId: state.pathParameters['id']!,
                        ),
                      ),
                      GoRoute(
                        path: 'pools/:poolId',
                        builder: (context, state) {
                          final poolId = state.pathParameters['poolId'];
                          return PoolFormScreen(
                            facilityId: state.pathParameters['id']!,
                            poolId: poolId == 'new' ? null : poolId,
                          );
                        },
                        routes: [
                          GoRoute(
                            path: 'spaces',
                            builder: (context, state) => PoolSpacesScreen(
                              facilityId: state.pathParameters['id']!,
                              poolId: state.pathParameters['poolId']!,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.ownerEarnings,
                builder: (context, state) => const OwnerEarningsScreen(),
                routes: [
                  GoRoute(
                    path: 'payouts/:id',
                    builder: (context, state) =>
                        PayoutScreen(id: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.ownerActivity,
                builder: (context, state) => const ActivityScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.ownerProfile,
                builder: (context, state) => const ProfileScreen(),
                routes: [
                  GoRoute(
                    path: 'documents',
                    builder: (context, state) => const OwnerDocumentsScreen(),
                  ),
                  GoRoute(
                    path: 'gst',
                    builder: (context, state) => const OwnerGstScreen(),
                  ),
                  GoRoute(
                    path: 'guards',
                    builder: (context, state) => const GuardsScreen(),
                    routes: [
                      GoRoute(
                        path: ':guardId',
                        builder: (context, state) =>
                            GuardScreen(id: state.pathParameters['guardId']!),
                      ),
                    ],
                  ),
                  GoRoute(
                    path: 'details',
                    builder: (context, state) => const MyDetailsScreen(),
                  ),
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) => const EditProfileScreen(),
                  ),
                  GoRoute(
                    path: 'help',
                    builder: (context, state) => const HelpScreen(),
                    routes: [
                      GoRoute(
                        path: 'new',
                        builder: (context, state) => const NewTicketScreen(),
                      ),
                      GoRoute(
                        path: ':ticketId',
                        builder: (context, state) =>
                            TicketScreen(id: state.pathParameters['ticketId']!),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
