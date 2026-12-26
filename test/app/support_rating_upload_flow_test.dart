import 'dart:typed_data';

import 'package:app/app/app.dart';
import 'package:app/core/config/app_identity.dart';
import 'package:app/core/files/located_photo.dart';
import 'package:app/core/files/picked_file.dart';
import 'package:app/core/location/location_service.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/features/booking/ui/rate_booking_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Help and support, rating a completed booking, and the owner's document
/// and photo uploads, through the real router and screens.
void main() {
  Future<void> start(
    WidgetTester tester,
    Harness h, {
    List<String> roles = const ['customer'],
  }) async {
    h.http.respond(200, {'data': userJson(roles: roles)});
    await tester.pumpWidget(
      ProviderScope(overrides: h.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
  }

  /// Signs in as an owner and opens Profile > Documents, where the Aadhaar
  /// and PAN cards are kept after the owner-details screen.
  Future<void> openDocuments(WidgetTester tester, Harness h) async {
    h.http.stubs['/owner/bookings'] = pageJson(const []);
    await start(tester, h, roles: ['customer', 'owner']);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
  }

  List<RequestOptions> writes(Harness h) =>
      h.http.requests.where((r) => r.method != 'GET').toList();

  Map<String, dynamic> ticketJson({
    String status = 'open',
    List<Map<String, dynamic>> messages = const [],
  }) => {
    'id': '01M4JQSZSNAVTVCMS8A7AJ0TKT',
    'reference': 'ST-7K2M9QXP',
    'subject': 'Refund not received',
    'category': 'payment',
    'category_label': 'Payment or refund',
    'priority': 'medium',
    'status': status,
    'booking_id': null,
    'resolved_at': null,
    'last_message_at': '2026-11-02T04:10:00Z',
    'created_at': '2026-11-02T04:00:00Z',
    'messages': messages,
  };

  Map<String, dynamic> message(String body, {bool staff = false}) => {
    'id': 'm-${body.hashCode}',
    'from_staff': staff,
    'author': null,
    'body': body,
    'created_at': '2026-11-02T04:05:00Z',
  };

  group('help and support', () {
    testWidgets('a customer opens a ticket and reads the reply', (
      tester,
    ) async {
      final h = Harness(token: validToken());
      h.http.stubs['/support/tickets'] = {
        'data': <Object?>[],
        'meta': {'page': 1, 'per_page': 50, 'total': 0, 'last_page': 1},
      };
      h.http.stubs['/support/categories'] = {
        'data': [
          {'code': 'booking', 'name': 'Booking'},
          {'code': 'payment', 'name': 'Payment or refund'},
        ],
      };
      await start(tester, h);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Help and support'));
      await tester.tap(find.text('Help and support'));
      await tester.pumpAndSettle();
      expect(find.text('No questions yet'), findsOneWidget);

      await tester.tap(find.widgetWithText(PrimaryButton, 'Contact support'));
      await tester.pumpAndSettle();

      // Nothing is sent until the form is complete.
      await tester.tap(find.widgetWithText(PrimaryButton, 'Send'));
      await tester.pumpAndSettle();
      expect(find.text('Choose what it is about.'), findsOneWidget);
      expect(writes(h), isEmpty);

      await tester.tap(find.text('What is it about?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Payment or refund').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.bySemanticsLabel('Subject'),
          matching: find.byType(TextField),
        ),
        'Refund not received',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Details'),
        'I cancelled early but have not seen my refund.',
      );

      final opened = ticketJson(
        messages: [message('I cancelled early but have not seen my refund.')],
      );
      h.http.respond(201, {'data': opened});
      h.http.stubs['/support/tickets/${opened['id']}'] = {
        'data': ticketJson(
          status: 'in_progress',
          messages: [
            message('I cancelled early but have not seen my refund.'),
            message('Your refund was sent today.', staff: true),
          ],
        ),
      };
      await tester.tap(find.widgetWithText(PrimaryButton, 'Send'));
      await tester.pumpAndSettle();

      final sent = writes(h).single;
      expect(sent.path, '/support/tickets');
      expect(sent.data, {
        'category': 'payment',
        'subject': 'Refund not received',
        'description': 'I cancelled early but have not seen my refund.',
      });
      expect(find.text('ST-7K2M9QXP'), findsOneWidget);
      expect(find.text('Your refund was sent today.'), findsOneWidget);
      expect(find.text('Support'), findsOneWidget);

      h.http.respond(200, {
        'data': ticketJson(
          status: 'in_progress',
          messages: [
            message('I cancelled early but have not seen my refund.'),
            message('Your refund was sent today.', staff: true),
            message('Thank you!'),
          ],
        ),
      });
      await tester.enterText(
        find.widgetWithText(TextField, 'Reply'),
        'Thank you!',
      );
      await tester.tap(find.byTooltip('Send'));
      await tester.pumpAndSettle();

      expect(writes(h).last.path, '/support/tickets/${opened['id']}/messages');
      expect(writes(h).last.data, {'body': 'Thank you!'});
      expect(find.text('Thank you!'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a closed ticket cannot be answered', (tester) async {
      final h = Harness(token: validToken());
      final closed = ticketJson(status: 'closed', messages: [message('Hi')]);
      h.http.stubs['/support/tickets'] = {
        'data': [closed],
        'meta': {'page': 1, 'per_page': 50, 'total': 1, 'last_page': 1},
      };
      h.http.stubs['/support/tickets/${closed['id']}'] = {'data': closed};
      await start(tester, h);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Help and support'));
      await tester.tap(find.text('Help and support'));
      await tester.pumpAndSettle();
      expect(find.text('Closed'), findsOneWidget);
      await tester.tap(find.text('Refund not received'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('This conversation is closed'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextField, 'Reply'), findsNothing);
    });
  });

  group('rating', () {
    testWidgets('a completed booking can be rated once', (tester) async {
      final h = Harness(token: validToken());
      final done = bookingJson(status: 'completed');
      h.http.stubs['/bookings'] = bookingsJson([done]);
      h.http.stubs['/bookings/$bookingId'] = {'data': done};
      await start(tester, h);

      await tester.tap(find.text('Bookings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Past'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BK-K2M5XCN4'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('How was your parking?'));
      final send = find.widgetWithText(SecondaryButton, 'Send rating');
      expect(
        tester.widget<SecondaryButton>(send).onPressed,
        isNull,
        reason: 'no score chosen yet',
      );

      await tester.ensureVisible(find.byTooltip('4 out of 5'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('4 out of 5'));
      await tester.pumpAndSettle();
      final comment = find.widgetWithText(TextField, 'Comment (optional)');
      await tester.dragUntilVisible(
        comment,
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      await tester.enterText(comment, 'Easy to find.');
      h.http.respond(201, {
        'data': {
          'id': 'r1',
          'score': 4,
          'comment': 'Easy to find.',
          'created_at': '2026-11-02T04:30:00Z',
        },
      });
      h.http.stubs['/bookings/$bookingId'] = {
        'data': bookingJson(status: 'completed', myRating: 4),
      };
      await tester.dragUntilVisible(
        send,
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      await tester.tap(send);
      await tester.pumpAndSettle();

      final rated = writes(h).single;
      expect(rated.path, '/bookings/$bookingId/rating');
      expect(rated.data, {'score': 4, 'comment': 'Easy to find.'});
      expect(find.text('Your rating'), findsOneWidget);
      expect(find.text('How was your parking?'), findsNothing);
    });

    testWidgets('a facility shows its score', (tester) async {
      final h = Harness(token: validToken());
      h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
      final lot = lotJson();
      (lot['data']! as Map<String, dynamic>)['rating'] = {
        'average': '4.5',
        'count': 12,
      };
      h.http.stubs['/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9'] = lot;
      await start(tester, h);

      await tester.tap(find.text('MG Road Metro Parking'));
      await tester.pumpAndSettle();

      expect(find.text('4.5 · 12 ratings'), findsOneWidget);
    });

    testWidgets('a facility lists its reviews, newest first', (tester) async {
      final h = Harness(token: validToken());
      h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
      final lot = lotJson();
      (lot['data']! as Map<String, dynamic>)['rating'] = {
        'average': '4.0',
        'count': 2,
      };
      h.http.stubs['/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9'] = lot;
      h.http.stubs['/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9/ratings'] = {
        'data': [
          {
            'id': 'r2',
            'score': 5,
            'comment': 'Easy to find and safe.',
            'created_at': '2026-11-03T10:00:00Z',
          },
          {
            'id': 'r1',
            'score': 3,
            'comment': null,
            'created_at': '2026-11-01T10:00:00Z',
          },
        ],
        'summary': {'average': '4.0', 'count': 2},
      };
      await start(tester, h);

      await tester.tap(find.text('MG Road Metro Parking'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Easy to find and safe.'),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );

      expect(find.text('Reviews'), findsOneWidget);
      expect(find.text('Easy to find and safe.'), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is RatingStars && w.score == 5),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is RatingStars && w.score == 3),
        findsOneWidget,
      );
      expect(find.textContaining('Nov'), findsWidgets);
    });

    testWidgets('a facility without reviews says so', (tester) async {
      final h = Harness(token: validToken());
      h.http.stubs['/parking-lots'] = searchJson([summaryJson()]);
      h.http.stubs['/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9'] = lotJson();
      h.http.stubs['/parking-lots/01M4JQSZSNAVTVCMS8A7AJ0WJ9/ratings'] = {
        'data': <Object?>[],
        'summary': {'average': null, 'count': 0},
      };
      await start(tester, h);

      await tester.tap(find.text('MG Road Metro Parking'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.textContaining('No reviews yet'),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );

      expect(find.textContaining('No reviews yet'), findsOneWidget);
    });
  });

  group('owner uploads', () {
    testWidgets(
      'an applicant adds an Aadhaar card, and a wrong number asks them to verify it',
      (tester) async {
        final h = Harness(token: validToken());
        h.tokens.registrationIntent = 'owner';
        h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
        h.http.stubs['/owner/application/documents'] = {'data': <Object?>[]};
        await openDocuments(tester, h);
        expect(find.text('Not added yet'), findsWidgets);
        // Identity cards on screen: no screenshots.
        expect(h.secureScreen.isSecure, isTrue);

        await tester.ensureVisible(find.text('Add Aadhaar card').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Aadhaar card').first);
        await tester.pumpAndSettle();
        // The Aadhaar card and the sheet each ask (the PAN step too while
        // it is built).
        expect(
          h.secureScreen.holders,
          greaterThanOrEqualTo(2),
          reason: 'the sheet asks too',
        );

        // A wrong check digit: nothing is sent, the owner is asked to verify it.
        await tester.enterText(find.byType(TextField).last, '234123412345');
        await tester.pumpAndSettle();
        expect(find.text('2341 2341 2345'), findsOneWidget);
        await tester.tap(find.text('Save card'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Please verify your Aadhaar number'),
          findsOneWidget,
        );
        expect(find.text('Choose a photo or PDF of the card.'), findsOneWidget);
        expect(writes(h), isEmpty);
        // Only a masked Aadhaar is asked for.
        expect(find.textContaining('Upload a masked Aadhaar'), findsOneWidget);

        final card = {
          'id': 'd9',
          'type': 'identity',
          'file_name': 'aadhaar.jpg',
          'mime_type': 'image/jpeg',
          'size_bytes': 2048,
          'url': 'https://files.test/d9',
          'created_at': '2026-11-02T04:00:00Z',
          'document_number': 'XXXX XXXX 2346',
          'is_expired': false,
        };
        await tester.enterText(find.byType(TextField).last, '234123412346');
        h.files.next = pickedFile('aadhaar.jpg');
        await tester.tap(find.text('Choose a photo or PDF of the card'));
        await tester.pumpAndSettle();
        h.http.respond(201, {'data': card});
        h.http.stubs['/owner/application/documents'] = {
          'data': [card],
        };
        await tester.tap(find.text('Save card'));
        await tester.pumpAndSettle();

        final upload = writes(h).single;
        expect(upload.path, '/owner/application/documents');
        // The picker's copy of the card is deleted once it is uploaded.
        expect(h.files.cleared, 1);
        expect(
          h.secureScreen.holders,
          greaterThanOrEqualTo(2),
          reason: 'the card sheet closed and the DigiLocker sheet opened',
        );
        expect(Map.fromEntries((upload.data as FormData).fields), {
          'type': 'identity',
          'document_number': '234123412346',
          'identity_kind': 'aadhaar',
        });
        expect(find.text('Number: XXXX XXXX 2346'), findsOneWidget);

        // Next the Aadhaar can be verified with DigiLocker; the owner can
        // do it later, and the documents page then asks for the PAN.
        expect(
          find.text('Verify your Aadhaar with DigiLocker'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Verify later'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify later'));
        await tester.pumpAndSettle();
        expect(writes(h), hasLength(1), reason: 'nothing sent to DigiLocker');
        expect(h.files.cleared, 1);
      },
    );

    testWidgets(
      'an Aadhaar card is verified with DigiLocker, only with consent',
      (tester) async {
        final h = Harness(token: validToken());
        h.tokens.registrationIntent = 'owner';
        h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
        Map<String, dynamic> aadhaar({String? status}) => {
          'id': 'd9',
          'type': 'identity',
          'file_name': 'aadhaar.jpg',
          'mime_type': 'image/jpeg',
          'size_bytes': 2048,
          'created_at': '2026-11-02T04:00:00Z',
          'document_number': 'XXXX XXXX 2346',
          'identity_verification': {'status': status, 'message': null},
        };
        h.http.stubs['/owner/application/documents'] = {
          'data': [aadhaar()],
        };
        await openDocuments(tester, h);

        await tester.ensureVisible(find.text('Verify with DigiLocker'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify with DigiLocker'));
        await tester.pumpAndSettle();

        // No consent: nothing is sent.
        await tester.tap(find.text('Verify with DigiLocker').last);
        await tester.pumpAndSettle();
        expect(
          find.text('Please agree before you continue to DigiLocker.'),
          findsOneWidget,
        );
        expect(writes(h), isEmpty);

        await tester.tap(find.byType(Checkbox));
        h.http.respond(200, {
          'data': {
            'status': 'started',
            'verification_id': 'v-1',
            'authorize_url': 'https://digilocker.test/authorize',
            'expires_at': '2026-11-02T04:15:00Z',
            'message': 'Continue in DigiLocker.',
          },
        });
        h.http.stubs['/owner/application/aadhaar-digilocker/v-1'] = {
          'data': {
            'status': 'verified',
            'aadhaar_last4': '2346',
            'message': 'Verified.',
          },
        };
        h.http.stubs['/owner/application/documents'] = {
          'data': [aadhaar(status: 'verified')],
        };
        await tester.tap(find.text('Verify with DigiLocker').last);
        await tester.pumpAndSettle();

        final send = writes(h).single;
        expect(send.path, '/owner/application/aadhaar-digilocker');
        expect(send.data, {'consent': true});
        expect(h.links.opened, [
          Uri.parse('https://digilocker.test/authorize'),
        ]);
        expect(find.text('Aadhaar ending 2346 verified.'), findsOneWidget);

        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Verified'), findsOneWidget);
        expect(find.text('Verify with DigiLocker'), findsNothing);
      },
    );

    testWidgets(
      'Aadhaar: number and masked card, then DigiLocker, then the PAN',
      (tester) async {
        final h = Harness(token: validToken());
        h.tokens.registrationIntent = 'owner';
        h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
        h.http.stubs['/owner/application/documents'] = {'data': <Object?>[]};
        await openDocuments(tester, h);

        await tester.ensureVisible(find.text('Add Aadhaar card').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Aadhaar card').first);
        await tester.pumpAndSettle();

        // 1. The number and the masked Aadhaar.
        expect(find.textContaining('Upload a masked Aadhaar'), findsOneWidget);
        final card = {
          'id': 'd9',
          'type': 'identity',
          'file_name': 'aadhaar.jpg',
          'mime_type': 'image/jpeg',
          'size_bytes': 2048,
          'created_at': '2026-11-02T04:00:00Z',
          'document_number': 'XXXX XXXX 2346',
          'identity_verification': {'status': null, 'message': null},
        };
        await tester.enterText(find.byType(TextField).last, '234123412346');
        h.files.next = pickedFile('aadhaar.jpg');
        await tester.tap(find.text('Choose a photo or PDF of the card'));
        await tester.pumpAndSettle();
        h.http.respond(201, {'data': card});
        h.http.stubs['/owner/application/documents'] = {
          'data': [card],
        };
        await tester.tap(find.text('Save card'));
        await tester.pumpAndSettle();
        expect(Map.fromEntries((writes(h).last.data as FormData).fields), {
          'type': 'identity',
          'document_number': '234123412346',
          'identity_kind': 'aadhaar',
        });

        // 2. DigiLocker, with the consent.
        final consent = tester
            .widget<Text>(
              find.descendant(
                of: find.byType(CheckboxListTile),
                matching: find.byType(Text),
              ),
            )
            .data!;
        expect(consent, contains('Government of India'));
        expect(consent, contains('Only the last 4 digits'));
        expect(consent, contains(appDisplayName));
        await tester.tap(find.byType(Checkbox));
        h.http.respond(200, {
          'data': {
            'status': 'started',
            'verification_id': 'v-1',
            'authorize_url': 'https://digilocker.test/authorize',
            'expires_at': '2026-11-02T04:15:00Z',
            'message': 'Continue in DigiLocker.',
          },
        });
        h.http.stubs['/owner/application/aadhaar-digilocker/v-1'] = {
          'data': {'status': 'awaiting', 'aadhaar_last4': null, 'message': ''},
        };
        await tester.ensureVisible(find.text('Verify with DigiLocker').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify with DigiLocker').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('Finish in DigiLocker'), findsOneWidget);

        // The owner comes back and says they have finished.
        h.http.stubs['/owner/application/aadhaar-digilocker/v-1'] = {
          'data': {
            'status': 'verified',
            'aadhaar_last4': '2346',
            'message': 'Verified.',
          },
        };
        await tester.ensureVisible(find.text("I've finished in DigiLocker"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("I've finished in DigiLocker"));
        await tester.pumpAndSettle();
        expect(find.text('Aadhaar ending 2346 verified.'), findsOneWidget);

        // 3. On the documents page, the PAN card is asked for next.
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Save card'), findsOneWidget);
        expect(find.textContaining('PAN'), findsWidgets);
      },
    );

    testWidgets('an identity card the picker cannot open is explained', (
      tester,
    ) async {
      final h = Harness(token: validToken());
      h.tokens.registrationIntent = 'owner';
      h.http.stubs['/owner/application'] = ownerJson(status: 'pending');
      h.http.stubs['/owner/application/documents'] = {'data': <Object?>[]};
      await openDocuments(tester, h);
      h.files.problem = PickProblem.unreadable;

      await tester.ensureVisible(find.text('Add Aadhaar card').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Aadhaar card').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose a photo or PDF of the card'));
      await tester.pumpAndSettle();

      expect(find.textContaining('could not be opened'), findsOneWidget);
      expect(writes(h), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the documents page shows only the Aadhaar and PAN cards', (
      tester,
    ) async {
      final h = Harness(token: validToken());
      h.http.stubs['/owner/bookings'] = pageJson(const []);
      h.http.stubs['/owner/application'] = ownerJson();
      h.http.stubs['/owner/application/documents'] = {
        'data': [
          {
            'id': 'd1',
            'type': 'identity',
            'file_name': 'aadhaar.pdf',
            'mime_type': 'application/pdf',
            'size_bytes': 2048,
            'created_at': '2026-11-02T04:00:00Z',
            'document_number': 'XXXX XXXX 2346',
          },
        ],
      };
      await start(tester, h, roles: ['customer', 'owner']);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();

      expect(find.text('Number: XXXX XXXX 2346'), findsOneWidget);
      expect(find.text('Add PAN card'), findsOneWidget);
      expect(find.text('Add a document'), findsNothing);
      expect(find.text('Other documents'), findsNothing);
      // Approved: kept as the verification record.
      expect(find.byTooltip('Remove document'), findsNothing);
    });

    testWidgets('an owner takes, reorders and removes facility photos', (
      tester,
    ) async {
      final h = Harness(token: validToken());
      h.http.stubs['/owner/bookings'] = pageJson(const []);
      final facility = facilityJson();
      const path = '/owner/parking-lots/$facilityId';
      h.http.stubs['/owner/parking-lots'] = pageJson([facility['data']]);
      h.http.stubs[path] = facility;
      await start(tester, h, roles: ['customer', 'owner']);
      await tester.tap(find.text('Facilities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MG Road Metro Parking'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.textContaining('No photos yet'),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      expect(find.textContaining('No photos yet'), findsOneWidget);

      Map<String, dynamic> withPhotos(List<String> ids) {
        final data = Map<String, dynamic>.from(
          facility['data']! as Map<String, dynamic>,
        );
        data['photos'] = [
          for (final id in ids) {'id': id, 'url': 'https://files.test/$id.jpg'},
        ];
        return {'data': data};
      }

      h.camera.next = pickedFile('front.jpg');
      h.http.respond(201, withPhotos(['p1', 'p2']));
      await _tapAddPhoto(tester);
      await tester.pumpAndSettle();
      final upload = writes(h).single;
      expect(upload.path, '$path/photos');
      // The camera: stamped with where and when.
      expect(h.camera.taken, 1);
      expect(h.files.asked, isEmpty);
      expect(h.location.preciseAsked, 1);
      final form = upload.data as FormData;
      expect(form.files.single.key, 'photo');
      expect(Map.fromEntries(form.fields), {
        'latitude': '12.9352000',
        'longitude': '77.6245000',
        'captured_at': '2026-11-02T04:00:00+00:00',
        'accuracy_m': '8.0',
      });
      expect(find.text('Photo 1 of 2'), findsWidgets);

      h.http.respond(200, withPhotos(['p2', 'p1']));
      await tester.tap(find.byTooltip('Move later').first);
      await tester.pumpAndSettle();
      expect(writes(h).last.path, '$path/photos/order');
      expect(writes(h).last.data, {
        'photo_ids': ['p2', 'p1'],
      });

      h.http.respond(200, withPhotos(['p1']));
      await tester.tap(find.byTooltip('Remove photo').first);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Remove photo'),
        ),
      );
      await tester.pumpAndSettle();
      expect(writes(h).last.method, 'DELETE');
      expect(writes(h).last.path, '$path/photos/p2');
      expect(find.text('Photo 1 of 1'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    /// An approved owner's draft facility, open at its photos.
    Future<Harness> atPhotos(WidgetTester tester) async {
      final h = Harness(token: validToken());
      h.http.stubs['/owner/bookings'] = pageJson(const []);
      final facility = facilityJson();
      h.http.stubs['/owner/parking-lots'] = pageJson([facility['data']]);
      h.http.stubs['/owner/parking-lots/$facilityId'] = facility;
      await start(tester, h, roles: ['customer', 'owner']);
      await tester.tap(find.text('Facilities'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MG Road Metro Parking'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Add a photo'),
        find.byType(ListView).last,
        const Offset(0, -200),
      );
      return h;
    }

    testWidgets('a facility photo from the gallery is sent without a stamp', (
      tester,
    ) async {
      final h = await atPhotos(tester);
      final data = Map<String, dynamic>.from(
        facilityJson()['data']! as Map<String, dynamic>,
      );
      data['photos'] = [
        {'id': 'p1', 'url': 'https://files.test/p1.jpg'},
      ];
      h.files.next = pickedFile('signboard.jpg');
      h.http.respond(201, {'data': data});

      await _tapAddPhoto(tester, source: 'Choose from gallery or files');
      await tester.pumpAndSettle();

      final upload = writes(h).single;
      expect(upload.path, '/owner/parking-lots/$facilityId/photos');
      expect(h.files.askedImages, [true]);
      expect(h.camera.taken, 0);
      expect(h.location.preciseAsked, 0);
      final form = upload.data as FormData;
      expect(form.files.single.key, 'photo');
      expect(form.fields, isEmpty);
      expect(tester.takeException(), isNull);
    });

    for (final (name, arrange, message, settings) in [
      (
        'no camera',
        (Harness h) => h.camera.problem = CaptureProblem.cameraUnavailable,
        "camera couldn't be opened",
        false,
      ),
      (
        'too large',
        (Harness h) => h.camera.problem = CaptureProblem.tooLarge,
        'larger than 5 MB',
        false,
      ),
      (
        'location refused',
        (Harness h) => h.location.failure = LocationFailure.denied,
        'Photos need your location',
        true,
      ),
      (
        'location blocked',
        (Harness h) => h.location.permission = LocationAccess.deniedForever,
        "Turn on location for this app in your phone's settings",
        true,
      ),
      (
        'location off',
        (Harness h) => h.location.failure = LocationFailure.serviceOff,
        'Location is off on this phone',
        true,
      ),
    ]) {
      testWidgets('a photo that cannot be taken is explained ($name)', (
        tester,
      ) async {
        final h = await atPhotos(tester);
        arrange(h);

        await _tapAddPhoto(tester);
        await tester.pumpAndSettle();

        expect(find.textContaining(message), findsOneWidget);
        expect(writes(h), isEmpty);
        expect(tester.takeException(), isNull);
        if (settings) {
          await tester.ensureVisible(find.text('Open settings'));
          await tester.tap(find.text('Open settings'));
          await tester.pumpAndSettle();
          expect(h.location.settingsOpened, 1);
        } else {
          expect(find.text('Open settings'), findsNothing);
        }
        h.location
          ..failure = null
          ..permission = LocationAccess.granted;

        // Nothing is stuck: the next photo goes up.
        final facility = facilityJson();
        final data = Map<String, dynamic>.from(
          facility['data']! as Map<String, dynamic>,
        );
        data['photos'] = [
          {'id': 'p1', 'url': 'https://files.test/p1.jpg'},
        ];
        h.camera.next = pickedFile('front.jpg');
        h.http.respond(201, {'data': data});
        await _tapAddPhoto(tester);
        await tester.pumpAndSettle();
        expect(writes(h).single.path, '/owner/parking-lots/$facilityId/photos');
        expect(find.textContaining(message), findsNothing);
      });
    }

    for (final (details, message) in [
      (
        {'distance_m': 240},
        "Take the photo at the facility. You're 240 m away.",
      ),
      (
        null,
        'Take the photo at the facility. This one was taken too far away.',
      ),
    ]) {
      testWidgets(
        'a photo taken away from the facility is refused ($details)',
        (tester) async {
          final h = await atPhotos(tester);
          h.http.respond(
            422,
            apiError('PHOTO_TOO_FAR_FROM_FACILITY', details: details),
          );
          await _tapAddPhoto(tester);
          await tester.pumpAndSettle();

          expect(find.text(message), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('a photo too old to use asks for a new one', (tester) async {
      final h = await atPhotos(tester);
      h.http.respond(422, apiError('PHOTO_TOO_OLD'));
      await _tapAddPhoto(tester);
      await tester.pumpAndSettle();

      expect(
        find.text('That photo is too old to use. Take a new photo.'),
        findsOneWidget,
      );
    });

    testWidgets('an unreadable answer to an upload does not lock the photos', (
      tester,
    ) async {
      final h = await atPhotos(tester);
      // A body the app cannot read as a facility.
      h.http.respond(201, {
        'data': {'unexpected': true},
      });

      await _tapAddPhoto(tester);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      final add = tester.widget<TextAction>(
        find.widgetWithText(TextAction, 'Add a photo'),
      );
      expect(add.onPressed, isNotNull);
    });
  });

  group('picked file names', () {
    test('a gallery file without an extension gets one from its content', () {
      expect(
        nameWithExtension(
          '1000012345',
          Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
        ),
        '1000012345.jpg',
      );
      expect(
        nameWithExtension(
          'img',
          Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D]),
        ),
        'img.png',
      );
      expect(nameWithExtension('front.jpg', Uint8List(4)), 'front.jpg');
      expect(nameWithExtension('unknown', Uint8List(4)), 'unknown');
    });
  });
}

/// Opens the photo sheet and picks [source]: the camera by default.
Future<void> _tapAddPhoto(
  WidgetTester tester, {
  String source = 'Take a photo',
}) async {
  final button = find.text('Add a photo');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.tap(find.text(source));
}
