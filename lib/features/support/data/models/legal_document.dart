import 'package:app/core/api/json_converters.dart';
import 'package:app/features/support/data/models/legal_kind.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'legal_document.freezed.dart';
part 'legal_document.g.dart';

/// The published version of a legal document. The body is plain text:
/// shown as text, never rendered as HTML or markdown.
@freezed
abstract class LegalDocument with _$LegalDocument {
  const LegalDocument._();

  const factory LegalDocument({
    required String id,
    @JsonKey(unknownEnumValue: LegalKind.unknown) required LegalKind kind,
    required String title,
    @Default('') String body,

    /// The day it applies from, as the API writes it (`2026-12-01`).
    String? effectiveOn,
    @UtcDateTimeConverter() DateTime? publishedAt,
  }) = _LegalDocument;

  factory LegalDocument.fromJson(Map<String, dynamic> json) =>
      _$LegalDocumentFromJson(json);

  /// The day it applies from, or null when the API gave none or an
  /// unreadable one. A calendar day, so it has no time zone.
  DateTime? get effectiveDate {
    final value = effectiveOn;
    if (value == null) return null;
    final parsed = DateTime.tryParse(value);
    return parsed == null
        ? null
        : DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

  /// The body's paragraphs: separated by blank lines, with single line
  /// breaks kept inside a paragraph.
  List<String> get paragraphs => [
    for (final paragraph
        in body.replaceAll('\r\n', '\n').split(RegExp(r'\n[ \t]*\n')))
      if (paragraph.trim().isNotEmpty) paragraph.trim(),
  ];
}
