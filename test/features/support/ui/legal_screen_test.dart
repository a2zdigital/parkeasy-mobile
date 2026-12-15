import 'dart:async';

import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/app_card.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:app/features/support/ui/legal_screen.dart';
import 'package:app/l10n/l10n.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/harness.dart';
import '../data/app_info_repository_test.dart' show appInfoJson, legalJson;

void main() {
  Future<void> open(
    WidgetTester tester,
    Harness harness, {
    LegalKind kind = LegalKind.privacyPolicy,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: harness.overrides,
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: LegalScreen(kind: kind),
        ),
      ),
    );
  }

  // Lets requests started by the last frame (the support contact) answer.
  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> notFound() => {
    'error': {'code': 'NOT_FOUND', 'message': 'Not found.'},
  };

  testWidgets('shows a skeleton while loading', (tester) async {
    final harness = Harness();
    final release = Completer<void>();
    harness.http.respondLater(200, legalJson(), release: release);

    await open(tester, harness);
    await tester.pump();

    expect(find.byType(SkeletonCard), findsWidgets);
    release.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SkeletonCard), findsNothing);
  });

  testWidgets('shows the title, the effective date and the paragraphs', (
    tester,
  ) async {
    final harness = Harness();
    harness.http.respond(
      200,
      legalJson(body: '<b>We</b> keep data.\n\nYou can ask us to delete it.'),
    );

    await open(tester, harness);
    await tester.pumpAndSettle();

    expect(harness.http.last.path, '/legal/privacy_policy');
    // The screen's title and the document's own title.
    expect(find.text('Privacy policy'), findsNWidgets(2));
    expect(find.text('Effective from December 1, 2026'), findsOneWidget);
    // Plain text: markup is shown as written, never rendered.
    expect(find.text('<b>We</b> keep data.'), findsOneWidget);
    expect(find.text('You can ask us to delete it.'), findsOneWidget);
  });

  testWidgets('the terms screen asks for the terms', (tester) async {
    final harness = Harness();
    harness.http.respond(200, legalJson(kind: 'terms_conditions'));

    await open(tester, harness, kind: LegalKind.termsConditions);
    await tester.pumpAndSettle();

    expect(harness.http.last.path, '/legal/terms_conditions');
    expect(find.text('Terms and conditions'), findsOneWidget);
  });

  testWidgets('says so when nothing is published yet', (tester) async {
    final harness = Harness();
    harness.http.respond(404, notFound());

    await open(tester, harness);
    await settle(tester);

    expect(find.text('Not published yet'), findsOneWidget);
    expect(find.byType(AppCard), findsNothing);
  });

  testWidgets('offers the web address to copy when nothing is published', (
    tester,
  ) async {
    final harness = Harness();
    harness.http
      ..respondTo('/app/info', 200, appInfoJson())
      ..respond(404, notFound());
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );

    await open(tester, harness);
    await settle(tester);
    expect(find.text('https://example.test/privacy'), findsOneWidget);

    await tester.tap(find.byTooltip('Copy link'));
    await tester.pumpAndSettle();

    expect(copied, ['https://example.test/privacy']);
    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets('a failure offers a retry that loads the document', (
    tester,
  ) async {
    final harness = Harness();
    harness.http.fail(DioExceptionType.connectionError);

    await open(tester, harness);
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);

    harness.http.respond(200, legalJson());
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Second paragraph.'), findsOneWidget);
  });
}
