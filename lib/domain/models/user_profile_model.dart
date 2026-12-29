import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_profile_model.freezed.dart';
part 'user_profile_model.g.dart';

@freezed
sealed class UserProfile with _$UserProfile {
  const UserProfile._();

  const factory UserProfile({
    required String username,
    required String name,
    required String email,
    required String phone,
    required String department,
    required String division,
    required String position,
    required String avatarUrl,
    @Default('') String role,
    @Default(<String>[]) List<String> roles,
    @Default(<String>[]) List<String> permissions,
  }) = _UserProfile;

  bool get canChecklistCleaning =>
      permissions.contains('akses-checklist-kebersihan') ||
      roles.contains('ob') ||
      role == 'ob';

  bool get isOb => canChecklistCleaning;

  bool get isObReport =>
      permissions.contains('akses-kelola-kebersihan') ||
      roles.contains('ob_report') ||
      role == 'ob_report' ||
      isSuperAdminRole;

  bool get isSuperAdminRole =>
      roles.contains('superadmin') ||
      roles.contains('Super Admin') ||
      roles.contains('super_admin') ||
      role == 'superadmin' ||
      role == 'Super Admin' ||
      role == 'super_admin';

  factory UserProfile.fromJson(Map<String, dynamic> json) =>
      _$UserProfileFromJson(json);
}
