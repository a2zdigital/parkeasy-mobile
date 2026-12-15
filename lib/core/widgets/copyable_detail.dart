import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/theme/app_theme.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A labelled value the person may want to use elsewhere, such as the
/// support email address: selectable, with a button that copies it. The
/// app cannot open a mail or phone app itself, so copying is the way.
class CopyableDetail extends StatelessWidget {
  const CopyableDetail({
    required this.icon,
    required this.label,
    required this.value,
    required this.copyLabel,
    super.key,
  });

  final IconData icon;
  final String label;
  final String value;

  /// What the copy button says to a screen reader: "Copy email address".
  final String copyLabel;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final copied = context.l10n.contactCopied;
    await Clipboard.setData(ClipboardData(text: value));
    messenger?.showSnackBar(SnackBar(content: Text(copied)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.text;

    return Row(
      children: [
        ExcludeSemantics(
          child: Icon(
            icon,
            size: AppSize.iconSmall,
            color: colors.textSecondary,
          ),
        ),
        const Gap.md(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: text.label.copyWith(color: colors.textSecondary),
              ),
              SelectableText(value, style: text.body),
            ],
          ),
        ),
        IconButton(
          tooltip: copyLabel,
          icon: const Icon(Icons.copy_outlined),
          onPressed: () => _copy(context),
        ),
      ],
    );
  }
}
