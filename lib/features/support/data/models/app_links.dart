import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_links.freezed.dart';
part 'app_links.g.dart';

/// Web addresses of the legal pages, as the server configures them. Any
/// may be missing.
@freezed
abstract class AppLinks with _$AppLinks {
  const AppLinks._();

  const factory AppLinks({
    String? privacyPolicy,
    String? termsConditions,
    String? accountDeletion,
  }) = _AppLinks;

  factory AppLinks.fromJson(Map<String, dynamic> json) =>
      _$AppLinksFromJson(json);

  /// The web address of a legal document, or null.
  String? forKind(LegalKind kind) {
    final link = switch (kind) {
      LegalKind.privacyPolicy => privacyPolicy,
      LegalKind.termsConditions => termsConditions,
      LegalKind.unknown => null,
    }?.trim();
    return link == null || link.isEmpty ? null : link;
  }
}
