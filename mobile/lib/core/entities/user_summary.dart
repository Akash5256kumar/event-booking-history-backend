import 'package:freezed_annotation/freezed_annotation.dart';

import 'wire_enums.dart';

part 'user_summary.freezed.dart';

/// The signed-in user as the whole app needs it (CONTRACTS §3 User, trimmed).
///
/// Held by `Session`. Features that need the full profile (phone, organisation…)
/// load it through their own repositories. Fields may only be added.
@freezed
sealed class UserSummary with _$UserSummary {
  /// Creates a user summary.
  const factory UserSummary({
    required int id,
    required String name,
    required String email,
    @Default(false) bool emailVerified,
    @Default(false) bool onboardingCompleted,
    @Default('user') String role,
    String? avatarUrl,
    String? city,
    String? country,

    /// IANA timezone from the profile (e.g. `Asia/Kolkata`).
    String? timezone,
    UsageType? usageType,
  }) = _UserSummary;

  const UserSummary._();

  /// First name for greetings ("Good morning, Asha").
  String get firstName => name.trim().split(RegExp(r'\s+')).first;
}
