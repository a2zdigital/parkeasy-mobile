import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/core/providers.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/core/widgets/api_error_text.dart';
import 'package:app/core/widgets/app_banner.dart';
import 'package:app/core/widgets/app_buttons.dart';
import 'package:app/core/widgets/app_text_field.dart';
import 'package:app/core/widgets/brand_scaffold.dart';
import 'package:app/core/widgets/otp_field.dart';
import 'package:app/features/auth/data/models/session.dart';
import 'package:app/features/auth/state/session_controller.dart';
import 'package:app/features/gate/data/guard_session.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Length of a gate guard's PIN.
const int guardPinLength = 4;

/// A gate guard signs in with the Guard ID and PIN their owner gave them.
/// Signing in starts their duty; signing out (in their profile) ends it.
/// The router opens the gate once the session starts.
class GuardSignInScreen extends ConsumerStatefulWidget {
  const GuardSignInScreen({super.key});

  @override
  ConsumerState<GuardSignInScreen> createState() => _GuardSignInScreenState();
}

class _GuardSignInScreenState extends ConsumerState<GuardSignInScreen> {
  final _guardId = TextEditingController();
  final _pin = TextEditingController();
  bool _busy = false;
  String? _idError;
  String? _pinError;
  ApiException? _failure;

  @override
  void dispose() {
    _guardId.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final l10n = context.l10n;
    final guardId = _guardId.text.trim();
    final pin = _pin.text.trim();
    setState(() {
      _idError = guardId.isEmpty ? l10n.guardIdMissing : null;
      _pinError = pin.length != guardPinLength ? l10n.guardPinMissing : null;
      _failure = null;
    });
    if (_idError != null || _pinError != null) return;

    setState(() => _busy = true);
    try {
      final data = await guardSignInRequest(
        ref.read(apiClientProvider),
        guardId: guardId,
        pin: pin,
        deviceName: switch (defaultTargetPlatform) {
          TargetPlatform.android => 'Android phone (gate)',
          TargetPlatform.iOS => 'iPhone (gate)',
          _ => 'Gate device',
        },
      );
      await ref
          .read(sessionControllerProvider.notifier)
          .start(Session.fromJson(data));
    } on ApiException catch (failure) {
      if (!mounted) return;
      _pin.clear();
      setState(() {
        _busy = false;
        _failure = failure;
      });
    }
  }

  String _failureText(ApiException failure) {
    final l10n = context.l10n;
    final left = failure.details?['attempts_left'];
    if (failure.code == ApiErrorCode.guardSignInFailed && left is int) {
      return l10n.errGuardSignInFailedLeft(left);
    }
    return l10n.describe(failure);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final failure = _failure;

    return BrandScaffold(
      title: l10n.guardSignInTitle,
      subtitle: l10n.guardSignInBody,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Gap.sm(),
          AppTextField(
            label: l10n.guardIdLabel,
            hintText: l10n.guardIdHint,
            controller: _guardId,
            autofocus: true,
            enabled: !_busy,
            errorText: _idError,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
              LengthLimitingTextInputFormatter(12),
            ],
            onChanged: (_) => setState(() => _idError = null),
          ),
          const Gap.md(),
          OtpField(
            label: l10n.guardPinLabel,
            length: guardPinLength,
            controller: _pin,
            enabled: !_busy,
            errorText: _pinError,
            onCompleted: (_) => _submit(),
          ),
          const Gap.sm(),
          Text(
            l10n.guardSignInNote,
            style: context.text.bodySmall.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          if (failure != null) ...[
            const Gap.md(),
            AppBanner(tone: StatusTone.danger, message: _failureText(failure)),
          ],
        ],
      ),
      bottom: PrimaryButton(
        label: l10n.guardSignInAction,
        isLoading: _busy,
        onPressed: _submit,
      ),
    );
  }
}
