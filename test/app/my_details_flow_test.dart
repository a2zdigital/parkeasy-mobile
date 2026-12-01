import 'package:app/app/app.dart';
import 'package:app/features/profile/ui/my_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

void main() {
  Future<void> openProfile(WidgetTester tester, Harness h) async {
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
  }

  testWidgets('a customer who has not applied sees their personal details', (
    tester,
  ) async {
    final h = Harness(token: validToken())
      ..http.respond(200, {'data': userJson(email: 'asha@example.com')});
    await openProfile(tester, h);

    h.http.respond(404, {
      'error': {'code': 'OWNER_PROFILE_NOT_FOUND', 'message': 'None.'},
    });
    await tester.tap(find.byTooltip('My details'));
    await tester.pumpAndSettle();

    expect(find.byType(MyDetailsScreen), findsOneWidget);
    expect(find.text('Personal details'), findsOneWidget);
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('asha@example.com'), findsOneWidget);
    expect(find.text('Member since'), findsOneWidget);
    expect(find.text('Business details'), findsNothing);
    expect(find.text('Documents'), findsNothing);
  });

  testWidgets('an owner sees their business, documents and GST in one place', (
    tester,
  ) async {
    final h = Harness(token: validToken())
      ..http.respond(200, {
        'data': userJson(roles: const ['customer', 'owner']),
      });
    h.http.stubs['/owner/application'] = ownerJson();
    h.http.stubs['/owner/application/documents'] = {
      'data': [
        {
          'id': 'd1',
          'type': 'identity',
          'file_name': 'aadhaar.jpg',
          'mime_type': 'image/jpeg',
          'size_bytes': 2048,
          'created_at': '2026-11-02T04:00:00Z',
          'document_number': 'XXXX XXXX 2346',
          'is_expired': false,
          'identity_verification': {'status': 'verified'},
        },
        {
          'id': 'd2',
          'type': 'identity',
          'file_name': 'pan.pdf',
          'mime_type': 'application/pdf',
          'size_bytes': 4096,
          'created_at': '2026-11-02T04:05:00Z',
          'document_number': 'ABCPE1234F',
          'is_expired': false,
        },
      ],
    };
    h.http.stubs['/owner/gst-registrations'] = {
      'data': [
        {
          'id': 'g1',
          'gstin': '29ABCDE1234F1Z5',
          'legal_name': 'Ravi Parking Services',
          'state_code': '29',
          'status': 'verified',
        },
      ],
    };
    await openProfile(tester, h);

    await tester.tap(find.byTooltip('My details'));
    await tester.pumpAndSettle();

    expect(find.text('Business details'), findsOneWidget);
    expect(find.text('Ravi Parking Services'), findsWidgets);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Aadhaar card'), findsOneWidget);
    expect(find.text('XXXX XXXX 2346'), findsOneWidget);
    expect(find.text('PAN card'), findsOneWidget);
    expect(find.text('ABCPE1234F'), findsOneWidget);
    await tester.ensureVisible(find.text('29ABCDE1234F1Z5'));
    expect(find.text('29ABCDE1234F1Z5'), findsOneWidget);
    expect(find.byType(ErrorWidget), findsNothing);
  });
}
