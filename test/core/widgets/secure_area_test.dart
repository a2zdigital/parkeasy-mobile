import 'package:app/core/platform/secure_screen.dart';
import 'package:app/core/widgets/secure_area.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  testWidgets('protects the screen only while it is shown', (tester) async {
    final screen = FakeSecureScreen();
    final show = ValueNotifier(true);
    addTearDown(show.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [secureScreenProvider.overrideWithValue(screen)],
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: ValueListenableBuilder(
            valueListenable: show,
            builder: (context, visible, _) => visible
                ? const SecureArea(child: Text('Aadhaar'))
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );

    expect(find.text('Aadhaar'), findsOneWidget);
    expect(screen.isSecure, isTrue);

    show.value = false;
    await tester.pump();

    expect(screen.isSecure, isFalse);
  });
}
