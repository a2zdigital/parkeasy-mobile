import 'package:app/core/api/api_client.dart';
import 'package:app/core/providers.dart';
import 'package:app/features/support/data/models/app_info.dart';
import 'package:app/features/support/data/models/legal_document.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appInfoRepositoryProvider = Provider<AppInfoRepository>(
  (ref) => AppInfoRepository(ref.watch(apiClientProvider)),
);

/// What the server publishes about the app. Both calls are public: they
/// work signed in or not.
class AppInfoRepository {
  const AppInfoRepository(this._api);

  final ApiClient _api;

  /// The support contact and legal page links.
  Future<AppInfo> info() async =>
      AppInfo.fromJson(ApiClient.object(await _api.get('/app/info')));

  /// The published version of a legal document. Refused with NOT_FOUND
  /// while none is published.
  Future<LegalDocument> legal(LegalKind kind) async => LegalDocument.fromJson(
    ApiClient.object(await _api.get('/legal/${kind.wire}')),
  );
}
