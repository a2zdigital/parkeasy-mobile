import 'package:app/app/app.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/harness.dart';

/// Deleting the account from Profile, through the real router.
void main() {
  Future<Harness> openSheet(WidgetTester tester) async {
    final harness = Harness(token: validToken())
      ..http.respond(200, {'data': userJson()});
    await tester.pumpWidget(
      ProviderScope(overrides: harness.overrides, child: const App()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    final entry = find.text('Delete account');
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    return harness;
  }

  Future<void> confirm(WidgetTester tester) async {
    final button = find.widgetWithText(PrimaryButton, 'Delete account');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('a closed account returns to Welcome with a confirmation', (
    tester,
  ) async {
    final harness = await openSheet(tester);
    harness.http.respond(204, '');

    await confirm(tester);

    expect(harness.http.last.path, '/me');
    expect(harness.http.last.method, 'DELETE');
    expect(harness.tokens.token, isNull);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Your account is deleted.'), findsOneWidget);
    expect(
      harness.http.requests.where((r) => r.path == '/auth/logout'),
      isEmpty,
    );
  });

  testWidgets('a refused closure keeps the person signed in', (tester) async {
    final harness = await openSheet(tester);
    harness.http.respond(409, {
      'error': {
        'code': 'ACCOUNT_CLOSURE_NOT_ALLOWED',
        'message': 'You have a booking that has not ended yet.',
      },
    });

    await confirm(tester);

    expect(
      find.text('You have a booking that has not ended yet.'),
      findsOneWidget,
    );
    expect(harness.tokens.token, isNotNull);
    expect(find.text('Log in'), findsNothing);
  });
}
