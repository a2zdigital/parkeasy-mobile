import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/owner/ui/facility_form_screen.dart';
import 'package:app/features/owner/ui/facility_screen.dart';
import 'package:app/features/owner/ui/owner_facilities_screen.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../support/fakes.dart';
import '../../../support/harness.dart';

void main() {
  // The harness clock is 2026-11-02.
  Map<String, dynamic> data(Map<String, dynamic> json) =>
      json['data']! as Map<String, dynamic>;

  Map<String, dynamic> facility({
    String status = 'approved',
    Map<String, Object?> extra = const {},
  }) {
    final json = facilityJson(status: status, withPool: true, withHours: true);
    return {
      'data': {...json['data']! as Map<String, dynamic>, ...extra},
    };
  }

  Future<Harness> pump(
    WidgetTester tester,
    Widget screen, {
    void Function(Harness h)? stubs,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final h = Harness(token: validToken());
    h.http.stubs['/owner/parking-lot-options'] = optionsJson();
    stubs?.call(h);
    final router = GoRouter(
      initialLocation: '/screen',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Text('home'),
          routes: [GoRoute(path: 'screen', builder: (_, _) => screen)],
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: h.overrides,
        child: MaterialApp.router(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return h;
  }

  group('who controls the place', () {
    testWidgets('is required to create a facility', (tester) async {
      await pump(tester, const FacilityFormScreen());

      expect(find.text('Who controls this place?'), findsOneWidget);
      await tester.tap(find.text('Create facility'));
      await tester.pumpAndSettle();

      expect(find.text('Choose who controls this place.'), findsOneWidget);
    });

    testWidgets('is sent, with the document hint for the choice', (
      tester,
    ) async {
      final h = await pump(
        tester,
        const FacilityFormScreen(facilityId: facilityId),
        stubs: (h) => h.http.stubs['/owner/parking-lots/$facilityId'] =
            facility(status: 'draft'),
      );

      await tester.ensureVisible(find.text('I rent it'));
      await tester.tap(find.text('I rent it'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          "Upload your landlord's NOC or your rent agreement as the "
          'property document.',
        ),
        findsOneWidget,
      );

      h.http.respondTo(
        '/owner/parking-lots/$facilityId',
        200,
        facility(status: 'draft', extra: {'control_type': 'rent'}),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final patch = h.http.requests.firstWhere((r) => r.method == 'PATCH');
      expect((patch.data as Map<String, dynamic>)['control_type'], 'rent');
    });

    testWidgets('a field error from the API shows under the choice', (
      tester,
    ) async {
      final h = await pump(
        tester,
        const FacilityFormScreen(facilityId: facilityId),
        stubs: (h) => h.http.stubs['/owner/parking-lots/$facilityId'] =
            facility(status: 'draft'),
      );
      h.http.respondTo('/owner/parking-lots/$facilityId', 422, {
        'error': {
          'code': 'VALIDATION_FAILED',
          'message': 'Invalid.',
          'details': {
            'control_type': ['Choose how you control this place.'],
          },
        },
      });
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Choose how you control this place.'), findsOneWidget);
    });

    testWidgets('is shown but fixed once approved', (tester) async {
      await pump(
        tester,
        const FacilityFormScreen(facilityId: facilityId),
        stubs: (h) => h.http.stubs['/owner/parking-lots/$facilityId'] =
            facility(extra: {'control_type': 'own'}),
      );

      expect(
        find.text("This can't be changed after the facility is approved."),
        findsOneWidget,
      );
    });
  });

  group('status', () {
    Future<void> detail(
      WidgetTester tester,
      Map<String, Object?> extra, {
      String status = 'approved',
    }) => pump(
      tester,
      const FacilityScreen(id: facilityId),
      stubs: (h) => h.http.stubs['/owner/parking-lots/$facilityId'] = facility(
        status: status,
        extra: extra,
      ),
    );

    testWidgets('probation shows its end and the earnings note', (
      tester,
    ) async {
      await detail(tester, {
        'approval_tier': 'medium',
        'probation_until': '2026-12-01T00:00:00Z',
      });

      expect(
        find.textContaining('on probation until Dec 1, 2026'),
        findsOneWidget,
      );
      expect(
        find.textContaining('paid 7 days after the booking ends'),
        findsOneWidget,
      );
    });

    testWidgets('a past probation is just live', (tester) async {
      await detail(tester, {'probation_until': '2026-10-01T00:00:00Z'});

      expect(find.textContaining('probation'), findsNothing);
      expect(
        find.text('Live. Customers can find and book this facility.'),
        findsOneWidget,
      );
    });

    testWidgets('a staff pause shows the reason and the review', (
      tester,
    ) async {
      await detail(tester, {
        'paused_at': '2026-11-01T00:00:00Z',
        'pause_reason': 'Reported by a customer',
      });

      expect(
        find.textContaining('Paused by our team: Reported by a customer.'),
        findsOneWidget,
      );
      expect(find.textContaining('Support will contact you.'), findsOneWidget);
    });

    testWidgets('a review by staff is explained without the word tier', (
      tester,
    ) async {
      await detail(tester, {'approval_tier': 'high'}, status: 'pending');

      expect(find.textContaining('more than 50 spaces'), findsOneWidget);
      expect(find.textContaining('tier'), findsNothing);
    });

    testWidgets('the photo count asks for 3', (tester) async {
      await detail(tester, const {}, status: 'draft');

      expect(
        find.text('Take at least 3 photos. None taken yet.'),
        findsOneWidget,
      );
    });

    testWidgets('an old facility without the new fields renders', (
      tester,
    ) async {
      await detail(tester, const {});

      expect(tester.takeException(), isNull);
      expect(
        find.text('Live. Customers can find and book this facility.'),
        findsOneWidget,
      );
    });

    testWidgets('the list shows probation and a staff pause', (tester) async {
      final onProbation = data(
        facility(extra: {'probation_until': '2026-12-01T00:00:00Z'}),
      );
      final held = {
        ...data(
          facility(
            extra: {
              'paused_at': '2026-11-01T00:00:00Z',
              'pause_reason': 'Reported by a customer',
            },
          ),
        ),
        'id': '01M4JQSZSNAVTVCMS8A7AJ0WJ8',
      };
      final old = {
        ...data(facility(status: 'pending')),
        'id': '01M4JQSZSNAVTVCMS8A7AJ0WJ7',
      };
      await pump(
        tester,
        const OwnerFacilitiesScreen(),
        stubs: (h) => h.http.stubs['/owner/parking-lots'] = pageJson([
          onProbation,
          held,
          old,
        ]),
      );

      expect(find.text('On probation until Dec 1, 2026'), findsOneWidget);
      expect(find.text('Paused by our team'), findsOneWidget);
      expect(find.text('Reported by a customer'), findsOneWidget);
      expect(find.text('In review'), findsOneWidget);
    });
  });
}
