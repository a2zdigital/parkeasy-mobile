import 'package:app/core/config/app_identity.dart';
import 'package:app/core/config/brand_assets.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/features/auth/ui/launch_screen.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The welcome screen opens with the full logo: the mark and the drawn
/// wordmark, never the name set in a font.
void main() {
  Widget app() => MaterialApp(
    theme: AppTheme.light(),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: const LaunchScreen(),
  );

  bool showsAsset(String path) => find
      .byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName == path,
      )
      .evaluate()
      .isNotEmpty;

  testWidgets('shows the mark and the wordmark artwork', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(showsAsset(BrandAssets.markOnDark), isTrue);
    expect(showsAsset(BrandAssets.wordmarkOnDark), isTrue);
    expect(find.text(appDisplayName), findsNothing);
  });

  testWidgets('a screen reader hears the name once, as the heading', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(appDisplayName), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the ways in work once the intro has played', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(LaunchScreen));
    expect(find.text(context.l10n.launchLogIn), findsOneWidget);
    expect(find.text(context.l10n.launchCreateAccount), findsOneWidget);
  });
}
