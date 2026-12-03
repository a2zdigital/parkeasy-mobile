import 'package:app/features/support/data/models/app_links.dart';
import 'package:app/features/support/data/models/support_contact.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_info.freezed.dart';
part 'app_info.g.dart';

/// What the server says about the app: how to reach support and where the
/// legal pages are. The product name it also sends is not read: the app's
/// name comes only from `appDisplayName`.
@freezed
abstract class AppInfo with _$AppInfo {
  const factory AppInfo({
    @Default(SupportContact()) SupportContact support,
    @Default(AppLinks()) AppLinks links,
  }) = _AppInfo;

  factory AppInfo.fromJson(Map<String, dynamic> json) =>
      _$AppInfoFromJson(json);

  /// Nothing known: what the app uses when the server cannot be asked.
  static const AppInfo empty = AppInfo();
}
