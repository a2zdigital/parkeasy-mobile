import 'package:app/app/app.dart';
import 'package:app/features/support/ui/legal_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/support/data/app_info_repository_test.dart'
    show appInfoJson, legalJson;
import '../support/fakes.dart';
import '../support/harness.dart';

/// The privacy policy, the terms and the support contact, through the real
/// router: from Welcome before signing in, and from Profile and Help after.
void main() {
  Future<void> start(WidgetTester tester, Harness h) async {
    if (h.tokens.token != null) {
      h.http.respond(200, {'data': userJson()});
    }
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  // Lets background requests (the support contact) answer.
  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await settle(tester);
  }

  final ticketsPage = {
    'data': [
      {
        'id': '01M4JQSZSNAVTVCMS8A7AJ0TKT',
        'reference': 'ST-7K2M9QXP',
        'subject': 'Refund not received',
        'category': 'payment',
        'category_label': 'Payment or refund',
        'status': 'open',
        'booking_id': null,
        'last_message_at': '2026-11-02T04:10:00Z',
        'created_at': '2026-11-02T04:00:00Z',
        'messages': <Object>[],
      },
    ],
  };

  testWidgets('a guest reads the privacy policy and terms from Welcome', (
    tester,
  ) async {
    final h = Harness();
    h.http.stubs['/legal/privacy_policy'] = legalJson();
    h.http.stubs['/legal/terms_conditions'] = legalJson(
      kind: 'terms_conditions',
    );
    await start(tester, h);
    expect(find.text('Log in'), findsOneWidget);

    await tap(tester, find.text('Privacy policy'));
    expect(find.byType(LegalScreen), findsOneWidget);
    expect(find.text('Second paragraph.'), findsOneWidget);

    await tester.pageBack();
    await settle(tester);
    await tap(tester, find.text('Terms and conditions'));
    expect(find.text('Terms and conditions'), findsOneWidget);
    expect(
      h.http.requests.map((r) => r.path),
      containsAll(['/legal/privacy_policy', '/legal/terms_conditions']),
    );
    expect(
      h.http.requests.every((r) => r.headers['Authorization'] == null),
      isTrue,
    );
  });

  testWidgets('Help shows the support contact and the legal pages', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    h.http.stubs['/support/tickets'] = ticketsPage;
    h.http.stubs['/app/info'] = appInfoJson();
    h.http.stubs['/legal/privacy_policy'] = legalJson();
    await start(tester, h);

    await tap(tester, find.text('Profile'));
    await tap(tester, find.text('Help and support'));

    expect(find.text('Contact us'), findsOneWidget);
    expect(find.text('help@example.test'), findsOneWidget);
    expect(find.text('+919000000009'), findsOneWidget);
    expect(find.byTooltip('Copy email address'), findsOneWidget);
    expect(find.byTooltip('Copy phone number'), findsOneWidget);
    expect(find.text('Refund not received'), findsOneWidget);

    // Below the tickets, in a lazily built list.
    await tester.dragUntilVisible(
      find.text('Privacy policy'),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tap(tester, find.text('Privacy policy'));
    expect(find.byType(LegalScreen), findsOneWidget);
    expect(find.text('Second paragraph.'), findsOneWidget);
  });

  testWidgets('Help still lists the tickets when the contact cannot load', (
    tester,
  ) async {
    final h = Harness(token: validToken());
    h.http.stubs['/support/tickets'] = ticketsPage;
    h.http.failFor('/app/info', DioExceptionType.connectionError);
    await start(tester, h);

    await tap(tester, find.text('Profile'));
    await tap(tester, find.text('Help and support'));

    expect(find.text('Refund not received'), findsOneWidget);
    expect(find.text('Contact us'), findsNothing);
    // Nothing is asked for again until Help is opened again.
    expect(h.http.requests.where((r) => r.path == '/app/info'), hasLength(1));
  });

  testWidgets('Profile links to the privacy policy and terms', (tester) async {
    final h = Harness(token: validToken());
    h.http.stubs['/legal/terms_conditions'] = legalJson(
      kind: 'terms_conditions',
    );
    await start(tester, h);

    await tap(tester, find.text('Profile'));
    expect(find.text('Privacy policy'), findsOneWidget);
    await tap(tester, find.text('Terms and conditions'));

    expect(find.byType(LegalScreen), findsOneWidget);
    expect(find.text('Second paragraph.'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsWidgets);
  });
}
