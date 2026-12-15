import 'package:app/core/api/api_error_code.dart';
import 'package:app/core/api/api_exception.dart';
import 'package:app/features/support/data/app_info_repository.dart';
import 'package:app/features/support/data/models/app_info.dart';
import 'package:app/features/support/data/models/legal_document.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The support contact and legal links. Kept for the session once loaded.
/// It is never an error and never blocks a screen: when the server cannot
/// be asked it is [AppInfo.empty], and the next screen that needs it asks
/// again.
final appInfoProvider = FutureProvider.autoDispose<AppInfo>((ref) async {
  final keep = ref.keepAlive();
  try {
    return await ref.watch(appInfoRepositoryProvider).info();
  } on Object {
    keep.close();
    return AppInfo.empty;
  }
});

/// The published version of a legal document, or null while none is
/// published. Any other failure is an error the screen offers to retry.
final legalDocumentProvider = FutureProvider.autoDispose
    .family<LegalDocument?, LegalKind>((ref, kind) async {
      try {
        return await ref.watch(appInfoRepositoryProvider).legal(kind);
      } on ApiException catch (failure) {
        if (failure.code == ApiErrorCode.notFound) return null;
        rethrow;
      }
    });
