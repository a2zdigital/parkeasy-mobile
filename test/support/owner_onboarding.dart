import 'package:app/core/widgets/app_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// One field's check, as `POST /owner/onboarding` answers it.
Map<String, Object?> fieldJson(
  String field,
  String status, {
  String? message,
}) => {
  'field': field,
  'status': status,
  'message_key': '$field.$status',
  'message': message ?? 'About $field.',
};

/// The answer to `POST /owner/onboarding`.
Map<String, Object?> onboardingJson({
  String status = 'pending',
  String applicationStatus = 'pending',
  List<Map<String, Object?>>? fields,
}) => {
  'data': {
    'status': status,
    'application': {
      'id': '01M4JQSZSNAVTVCMS8A7AJ0OWN',
      'business_name': 'Asha Parking',
      'contact_phone': '+919000000001',
      'verification_status': applicationStatus,
      'rejection_reason': null,
      'verified_at': null,
      'created_at': '2026-10-09T10:00:00Z',
    },
    'fields':
        fields ??
        [
          fieldJson('pan', 'verified', message: 'Your PAN is confirmed.'),
          fieldJson(
            'bank_account',
            'pending',
            message: 'Your bank account is saved. A person will confirm it.',
          ),
          fieldJson('upi_id', 'not_provided'),
          fieldJson('gstin', 'not_provided'),
        ],
    'optional': [
      {'item': 'aadhaar', 'via': 'digilocker'},
    ],
  },
};

Finder _field(String label) => find.descendant(
  of: find.bySemanticsLabel(label),
  matching: find.byType(TextField),
);

Future<void> enterOwnerField(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = _field(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

/// Fills the required owner details with valid values.
Future<void> fillOwnerDetails(
  WidgetTester tester, {
  String fullName = 'Asha Rao',
  String pan = 'ABCPE1234F',
}) async {
  await enterOwnerField(tester, 'Full name', fullName);
  await enterOwnerField(tester, 'PAN', pan);
  await enterOwnerField(tester, 'Account number', '123456789');
  await enterOwnerField(tester, 'Account number again', '123456789');
  await enterOwnerField(tester, 'IFSC', 'hdfc0001234');
  await tester.pumpAndSettle();
}

Future<void> sendOwnerDetails(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(PrimaryButton, 'Send details'));
  await tester.pumpAndSettle();
}
