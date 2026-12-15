import 'dart:async';

import 'package:app/core/platform/secure_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// While this is on screen, the screen cannot be captured (Android), so an
/// identity document or number never ends up in a screenshot, a screen
/// recording or the recent-apps preview.
class SecureArea extends ConsumerStatefulWidget {
  const SecureArea({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SecureArea> createState() => _SecureAreaState();
}

class _SecureAreaState extends ConsumerState<SecureArea> {
  late final SecureScreen _screen;

  @override
  void initState() {
    super.initState();
    _screen = ref.read(secureScreenProvider);
    unawaited(_screen.acquire());
  }

  @override
  void dispose() {
    unawaited(_screen.release());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
