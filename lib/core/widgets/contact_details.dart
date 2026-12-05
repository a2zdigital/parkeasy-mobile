import 'package:app/core/theme/app_dimensions.dart';
import 'package:app/core/widgets/copyable_detail.dart';
import 'package:app/l10n/l10n.dart';
import 'package:flutter/material.dart';

/// How to reach support: the email address and phone number that are
/// known, each selectable and copyable. Draws nothing when neither is.
class ContactDetails extends StatelessWidget {
  const ContactDetails({this.email, this.phone, super.key});

  final String? email;
  final String? phone;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final email = this.email;
    final phone = this.phone;
    if (email == null && phone == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (email != null)
          CopyableDetail(
            icon: Icons.mail_outline,
            label: l10n.contactEmail,
            value: email,
            copyLabel: l10n.contactCopyEmail,
          ),
        if (email != null && phone != null) const Gap.sm(),
        if (phone != null)
          CopyableDetail(
            icon: Icons.phone_outlined,
            label: l10n.contactPhone,
            value: phone,
            copyLabel: l10n.contactCopyPhone,
          ),
      ],
    );
  }
}
