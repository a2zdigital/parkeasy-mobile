import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Leaves the app, as the system back button does on the last page.
/// Behind a provider so tests see it instead of closing the test.
final appExitProvider = Provider<void Function()>(
  (ref) =>
      () => SystemNavigator.pop(),
);
