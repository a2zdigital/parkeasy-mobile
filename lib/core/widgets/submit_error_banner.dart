import 'dart:async';

import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Why a submit failed, where the person is looking: put it at the top of
/// the form or directly above the button. Each time the message appears
/// or changes it scrolls itself into view and is announced, so a failed
/// submit never looks like nothing happened. [actions] are the next steps.
class SubmitErrorBanner extends StatefulWidget {
  const SubmitErrorBanner({
    required this.message,
    this.actions = const [],
    super.key,
  });

  final String message;
  final List<Widget> actions;

  @override
  State<SubmitErrorBanner> createState() => _SubmitErrorBannerState();
}

class _SubmitErrorBannerState extends State<SubmitErrorBanner> {
  @override
  void initState() {
    super.initState();
    _reveal();
  }

  @override
  void didUpdateWidget(SubmitErrorBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final message = widget.message;
      SemanticsService.announce(message, Directionality.of(context));
      // Below the fold: bring it up. Above it: bring it down. Already in
      // view: stay put.
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        unawaited(Scrollable.ensureVisible(context, alignmentPolicy: policy));
      }
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppBanner(tone: StatusTone.danger, message: widget.message),
      for (final action in widget.actions)
        Align(alignment: AlignmentDirectional.centerStart, child: action),
    ],
  );
}
