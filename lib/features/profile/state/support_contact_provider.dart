import 'package:app/features/support/data/models/support_contact.dart';
import 'package:app/features/support/state/app_info_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// How to reach support, for Profile's sheets: empty until the server has
/// said, and when it cannot.
final supportContactProvider = Provider.autoDispose<SupportContact>(
  (ref) =>
      ref.watch(appInfoProvider).valueOrNull?.support ?? const SupportContact(),
);
