import 'dart:async';

import 'package:app/core/scanning/plate_frame_source.dart';
import 'package:app/core/scanning/plate_reader.dart';
import 'package:app/core/scanning/plate_scan_screen.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The camera, replaced: frames are pushed by the test as recognised text.
class FakePlateFrameSource implements PlateFrameSource {
  FakePlateFrameSource({this.failure});

  PlateCameraFailure? failure;
  final _frames = StreamController<String>.broadcast();
  int starts = 0;
  int stops = 0;
  int freezes = 0;
  int resumes = 0;
  int settingsOpened = 0;
  bool disposed = false;
  bool torch = false;

  void frame(String text) => _frames.add(text);

  @override
  Stream<String> get frames => _frames.stream;

  @override
  Future<void> start() async {
    starts++;
    if (failure case final failure?) throw PlateCameraException(failure);
  }

  @override
  Widget buildPreview(BuildContext context) =>
      const SizedBox.expand(key: ValueKey('fake-preview'));

  @override
  Future<bool> setTorch({required bool on}) async => torch = on;

  @override
  Future<void> freeze() async => freezes++;

  @override
  Future<void> resume() async => resumes++;

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> dispose() async {
    disposed = true;
    await _frames.close();
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

void main() {
  late FakePlateFrameSource source;
  List<String>? result;
  var returned = false;

  Future<void> open(WidgetTester tester) async {
    returned = false;
    result = null;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [plateFrameSourceProvider.overrideWithValue(() => source)],
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await const CameraPlateReader().read(context);
                returned = true;
              },
              child: const Text('scan'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('scan'));
    await tester.pumpAndSettle();
  }

  Future<void> frames(WidgetTester tester, String text, int count) async {
    for (var i = 0; i < count; i++) {
      source.frame(text);
      await tester.pump();
    }
  }

  setUp(() => source = FakePlateFrameSource());

  testWidgets('shows the viewfinder with the hint', (tester) async {
    await open(tester);
    expect(find.byKey(const ValueKey('fake-preview')), findsOneWidget);
    expect(find.text('Point at the number plate'), findsOneWidget);
    expect(source.starts, 1);
  });

  testWidgets('accepts a plate read in three frames in a row, then Use this '
      'returns it', (tester) async {
    await open(tester);
    await frames(tester, 'IND\nKA 01 AB 1234', 2);
    expect(find.text('Use this'), findsNothing);

    await frames(tester, 'IND\nKA 01 AB 1234', 1);
    await tester.pumpAndSettle();
    expect(find.text('KA 01 AB 1234'), findsOneWidget);
    expect(source.freezes, 1);

    await tester.tap(find.text('Use this'));
    await tester.pumpAndSettle();
    expect(returned, isTrue);
    expect(result, ['KA01AB1234']);
    expect(source.disposed, isTrue);
  });

  testWidgets('a two-line Bharat-series plate is read', (tester) async {
    await open(tester);
    await frames(tester, '22 BH\n1234 AB', 3);
    await tester.pumpAndSettle();
    expect(find.text('22 BH 1234 AB'), findsOneWidget);
  });

  testWidgets('Scan again goes back to the live camera', (tester) async {
    await open(tester);
    await frames(tester, 'KA01AB1234', 3);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan again'));
    await tester.pumpAndSettle();
    expect(find.text('Use this'), findsNothing);
    expect(source.resumes, 1);

    // One more read is not enough: the count starts again.
    await frames(tester, 'KA01AB1234', 1);
    expect(find.text('Use this'), findsNothing);
  });

  testWidgets('Type it instead returns no plate', (tester) async {
    await open(tester);
    await tester.tap(find.text('Type it instead'));
    await tester.pumpAndSettle();
    expect(returned, isTrue);
    expect(result, isNull);
    expect(source.disposed, isTrue);
  });

  testWidgets('camera refused: explains, opens settings, types instead', (
    tester,
  ) async {
    source.failure = PlateCameraFailure.denied;
    await open(tester);
    expect(find.textContaining('Camera access is off'), findsOneWidget);

    await tester.tap(find.text('Open settings'));
    expect(source.settingsOpened, 1);

    await tester.tap(find.text('Type it instead'));
    await tester.pumpAndSettle();
    expect(returned, isTrue);
    expect(result, isNull);
  });

  testWidgets('no camera is explained', (tester) async {
    source.failure = PlateCameraFailure.unavailable;
    await open(tester);
    expect(find.textContaining("isn't available"), findsOneWidget);
    expect(find.text('Open settings'), findsNothing);
  });

  testWidgets('tips after ten seconds without a plate', (tester) async {
    await open(tester);
    expect(find.textContaining('Hold steady'), findsNothing);
    await tester.pump(PlateScanScreen.tipsAfter);
    expect(find.textContaining('Hold steady'), findsOneWidget);
  });

  testWidgets('the torch toggles', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Turn on the light'));
    await tester.pump();
    expect(source.torch, isTrue);
    expect(find.byTooltip('Turn off the light'), findsOneWidget);
  });

  testWidgets('the camera is released in the background and reopened', (
    tester,
  ) async {
    await open(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(source.stops, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(source.starts, 2);
  });

  test('keeps only the text inside the guide band', () {
    const size = Size(720, 1280);
    expect(
      textInGuide([
        ('NO PARKING', const Rect.fromLTWH(100, 50, 300, 60)),
        ('AB 1234', const Rect.fromLTWH(100, 640, 400, 80)),
        ('MH 12', const Rect.fromLTWH(100, 540, 400, 80)),
      ], size),
      'MH 12\nAB 1234',
    );
  });
}
