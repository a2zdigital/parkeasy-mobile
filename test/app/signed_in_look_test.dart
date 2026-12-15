import 'package:app/app/app.dart';
import 'package:app/app/router.dart';
import 'package:app/app/routes.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_list_row.dart';
import 'package:app/core/widgets/brand_chrome.dart';
import 'package:app/core/widgets/day_scene.dart';
import 'package:app/core/widgets/welcome_scene.dart';
import 'package:app/features/booking/state/bookings_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// The signed-in header on the customer and owner pages, on different
/// screens. Any overflow fails the test. It shows the sign-in steps' city
/// by day, never by night.
void main() {
  const lotId = '01M4JQSZSNAVTVCMS8A7AJ0WJ9';
  const phone = Size(390, 844);

  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = phone,
    double textScale = 1,
    List<String> roles = const ['customer'],
    void Function(Harness h)? stubs,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final h = Harness(token: validToken());
    h.http.stubs['/parking-lots'] = searchJson([
      summaryJson(),
      summaryJson(id: 'b', name: 'Jayanagar 4th Block Parking'),
      summaryJson(id: 'c', name: 'Indiranagar Metro Parking'),
      summaryJson(id: 'd', name: 'Koramangala Parking'),
    ]);
    h.http.stubs['/parking-lots/$lotId'] = lotJson();
    h.http.stubs['/bookings'] = bookingsJson([bookingJson()]);
    h.http.stubs['/bookings/$bookingId'] = {'data': bookingJson()};
    h.http.stubs['/notifications'] = pageJson([notificationJson()]);
    h.http.stubs['/notifications/unread-count'] = unreadJson(1);
    h.http.stubs['/support/tickets'] = pageJson(const []);
    h.http.stubs['/support/categories'] = {'data': <Object>[]};
    h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    stubs?.call(h);
    h.http.respond(200, {'data': userJson(roles: roles)});

    final container = h.container();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> go(
    WidgetTester tester,
    ProviderContainer container,
    String route,
  ) async {
    container.read(routerProvider).go(route);
    await tester.pumpAndSettle();
  }

  for (final (name, size, scale) in [
    ('a phone', phone, 1.0),
    ('a small phone', const Size(360, 640), 1.0),
    ('a phone with large text', const Size(360, 740), 1.5),
    ('the smallest phone', const Size(320, 568), 1.0),
    ('a phone on its side', const Size(812, 375), 1.0),
    ('a tablet', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('every customer page has the header on $name', (tester) async {
      final container = await start(tester, size: size, textScale: scale);
      for (final route in [
        Routes.explore,
        Routes.parkingLot(lotId),
        Routes.bookings,
        Routes.booking(bookingId),
        Routes.activity,
        Routes.profile,
        Routes.profileEdit,
        Routes.profileDetails,
        Routes.profileHelp,
        '${Routes.profileHelp}/new',
      ]) {
        await go(tester, container, route);
        expect(tester.takeException(), isNull, reason: route);
        expect(find.byType(BrandHeader), findsOneWidget, reason: route);
        expect(find.byType(WelcomeScene), findsNothing, reason: route);
      }
    });
  }

  for (final (name, size, scale) in [
    ('a phone', phone, 1.0),
    ('a phone with large text', const Size(360, 740), 1.5),
    ('the smallest phone', const Size(320, 568), 1.0),
    ('a phone on its side', const Size(812, 375), 1.0),
    ('a tablet', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('the owner pages have the header on $name', (tester) async {
      const facilityId = lotId;
      final container = await start(
        tester,
        size: size,
        textScale: scale,
        roles: ['customer', 'owner'],
        stubs: (h) {
          final facility = facilityJson(
            status: 'approved',
            withPool: true,
            withHours: true,
          );
          h.http.stubs['/owner/parking-lots'] = pageJson([facility['data']]);
          h.http.stubs['/owner/parking-lots/$facilityId'] = facility;
          h.http.stubs['/owner/parking-lot-options'] = optionsJson();
          h.http.stubs['/owner/bookings'] = pageJson([bookingJson()]);
          h.http.stubs['/owner/bookings/$bookingId'] = {'data': bookingJson()};
          h.http.stubs['/owner/bookings/$bookingId/collection'] =
              collectionJson();
          h.http.stubs['/owner/earnings'] = earningsJson();
          h.http.stubs['/owner/payouts'] = pageJson(const []);
          h.http.stubs['/owner/earnings/entries'] = pageJson(const []);
          h.http.stubs['/owner/gst-registrations'] = {'data': <Object>[]};
          h.http.stubs['/owner/application'] = ownerJson();
        },
      );
      for (final route in [
        Routes.ownerBookings,
        Routes.ownerBooking(bookingId),
        Routes.ownerFacilities,
        Routes.ownerFacility(facilityId),
        Routes.ownerFacilityHours(facilityId),
        Routes.ownerFacilityNew,
        Routes.ownerEarnings,
        Routes.ownerActivity,
        Routes.ownerProfile,
        Routes.ownerProfileDocuments,
        Routes.ownerProfileGst,
        Routes.ownerProfileDetails,
      ]) {
        await go(tester, container, route);
        expect(tester.takeException(), isNull, reason: route);
        expect(find.byType(BrandHeader), findsOneWidget, reason: route);
        expect(find.byType(WelcomeScene), findsNothing, reason: route);
      }
    });
  }

  testWidgets('a pending owner application has the header too', (tester) async {
    final container = await start(tester);
    await go(tester, container, Routes.owner);
    expect(find.textContaining('We have your details'), findsOneWidget);
    expect(find.byType(BrandHeader), findsOneWidget);
  });

  testWidgets('a page opened from a tab goes back to it', (tester) async {
    final container = await start(tester);
    await go(tester, container, Routes.booking(bookingId));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Upcoming'), findsOneWidget);
  });

  testWidgets('tabs show the city; pages opened from them do not', (
    tester,
  ) async {
    DayScene scene() => tester.widget<DayScene>(find.byType(DayScene));

    final container = await start(tester);
    for (final route in [
      Routes.explore,
      Routes.bookings,
      Routes.activity,
      Routes.profile,
    ]) {
      await go(tester, container, route);
      expect(scene().showCity, isTrue, reason: route);
    }
    await go(tester, container, Routes.booking(bookingId));
    expect(scene().showCity, isFalse);
  });

  testWidgets('Explore greets the person; the search box is over the city', (
    tester,
  ) async {
    await start(tester);
    expect(find.text('Hi, Asha'), findsOneWidget);
    expect(find.text('Find parking'), findsOneWidget);

    final scene = tester.getRect(find.byType(DayScene));
    final field = tester.getRect(find.byType(TextField));
    expect(scene.height, AppSize.dayHeader);
    expect(field.top, lessThan(scene.bottom));
    expect(field.bottom, greaterThan(scene.bottom));
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });

  testWidgets('a guest on Explore is not greeted', (tester) async {
    final h = Harness();
    final container = h.container();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const App()),
    );
    await tester.pumpAndSettle();
    await go(tester, container, Routes.explore);
    expect(find.text('Find parking'), findsOneWidget);
    expect(find.textContaining('Hi, '), findsNothing);
  });

  testWidgets('the booking tabs are over the city and still change', (
    tester,
  ) async {
    final container = await start(tester);
    await go(tester, container, Routes.bookings);
    final scene = tester.getRect(find.byType(DayScene));
    expect(tester.getRect(find.text('Past')).top, lessThan(scene.bottom));

    await tester.tap(find.text('Past'));
    await tester.pumpAndSettle();
    expect(container.read(customerBookingTabProvider).name, 'past');
  });

  testWidgets('Profile centres the title, photo circle and name', (
    tester,
  ) async {
    final container = await start(tester);
    await go(tester, container, Routes.profile);
    final middle = phone.width / 2;
    final title = find.descendant(
      of: find.byType(BrandHeader),
      matching: find.text('Profile'),
    );
    for (final finder in [title, find.byType(AppAvatar), find.text('Asha')]) {
      expect(tester.getCenter(finder).dx, moreOrLessEquals(middle, epsilon: 1));
    }

    // The circle is over the city, and the name is below the circle.
    final photo = tester.getRect(find.byType(AppAvatar));
    final scene = tester.getRect(find.byType(DayScene));
    expect(photo.top, lessThan(scene.bottom));
    expect(tester.getRect(find.text('Asha')).top, greaterThan(photo.bottom));
    expect(find.text('Sign out').hitTestable(), findsOneWidget);
  });

  testWidgets('spaces and opening hours line up on the right', (tester) async {
    final container = await start(tester);
    await go(tester, container, Routes.parkingLot(lotId));

    // Where the words end, not the box they are in.
    double endOf(String label) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.text(label).first,
          matching: find.byType(RichText),
        ),
      );
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(
          baseOffset: 0,
          extentOffset: paragraph.text.toPlainText().length,
        ),
      );
      return paragraph.localToGlobal(Offset(boxes.last.right, 0)).dx;
    }

    // The card's inner edge: the page's and the card's padding.
    final edge = phone.width - AppSize.screenPadding - AppSpace.lg;
    for (final label in ['40 spaces', '1 space', 'Open 24 hours']) {
      expect(endOf(label), moreOrLessEquals(edge, epsilon: 2), reason: label);
    }
  });

  testWidgets('a short screen keeps the name, in the page', (tester) async {
    final container = await start(tester);
    Finder inHeader(String label) => find.descendant(
      of: find.byType(BrandHeader),
      matching: find.text(label),
    );

    await go(tester, container, Routes.parkingLot(lotId));
    expect(inHeader('MG Road Metro Parking'), findsOneWidget);

    tester.view.physicalSize = const Size(360, 600);
    await tester.pumpAndSettle();
    expect(inHeader('MG Road Metro Parking'), findsNothing);
    expect(find.text('MG Road Metro Parking'), findsOneWidget);
    expect(
      find.widgetWithText(PrimaryButton, 'Choose time').hitTestable(),
      findsOneWidget,
    );
  });

  testWidgets('what is typed stays when the keyboard shrinks the header', (
    tester,
  ) async {
    await start(tester);
    await tester.enterText(find.byType(TextField), 'MG');
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(find.text('MG'), findsOneWidget);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the parking list on Explore reaches the tab bar', (
    tester,
  ) async {
    await start(tester);
    final list = tester.getRect(find.byType(ListView).last);
    final bar = tester.getRect(find.byType(NavigationBar));
    expect(list.bottom, moreOrLessEquals(bar.top, epsilon: 2));
  });
}
