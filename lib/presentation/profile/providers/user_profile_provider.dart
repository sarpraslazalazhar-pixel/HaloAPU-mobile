import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/storage/secure_storage_helper.dart';
import '../../../domain/models/user_profile_model.dart';
import '../../../data/repositories/profile_repository.dart';

class UserProfileNotifier extends StateNotifier<UserProfile> {
  final ProfileRepository _profileRepo;

  UserProfileNotifier(this._profileRepo, [UserProfile? initial])
      : super(initial ?? _defaultUserProfile) {
    _loadFromCache();
    _fetchFromServer();
  }

  static const UserProfile _defaultUserProfile = UserProfile(
    username: '',
    name: 'Pengguna',
    email: '',
    phone: '',
    department: '',
    division: '',
    position: '',
    avatarUrl: '',
  );

  static const List<String> presetAvatarUrls = [
    'https://i.pravatar.cc/150?u=avatar_1',
    'https://i.pravatar.cc/150?u=avatar_2',
    'https://i.pravatar.cc/150?u=avatar_3',
    'https://i.pravatar.cc/150?u=avatar_4',
    'https://i.pravatar.cc/150?u=avatar_5',
    'https://i.pravatar.cc/150?u=avatar_6',
    'https://i.pravatar.cc/150?u=avatar_7',
    'https://i.pravatar.cc/150?u=avatar_8',
  ];

  Future<void> _loadFromCache() async {
    final dataStr = await SafeSecureStorage.read('user_data');
    if (dataStr != null) {
      final data = jsonDecode(dataStr);
      state = _fromJson(data);
    }
  }

  Future<void> _fetchFromServer() async {
    final result = await _profileRepo.getProfile();
    if (result['success']) {
      state = _fromJson(result['data']);
    }
  }

  Future<void> refresh() async {
    await _fetchFromServer();
  }

  UserProfile _fromJson(Map<String, dynamic> data) {
    final rawRoles = data['roles'];
    final roles = rawRoles is List
        ? rawRoles.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];
    final rawPermissions = data['permissions'];
    final permissions = rawPermissions is List
        ? rawPermissions
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    return UserProfile(
      username: data['username']?.toString() ?? '',
      name: data['name']?.toString() ?? 'Pengguna',
      email: data['email']?.toString() ?? '',
      phone: (data['phone'] ?? data['no_wa'] ?? '').toString(),
      department: data['department']?.toString() ?? '',
      division: data['division']?.toString() ?? '',
      position: data['position']?.toString() ?? '',
      avatarUrl:
          (data['avatarUrl'] ?? data['avatar_url'] ?? data['avatar'] ?? '')
              .toString(),
      role: data['role']?.toString() ?? (roles.isNotEmpty ? roles.first : ''),
      roles: roles,
      permissions: permissions,
    );
  }

  Future<Map<String, dynamic>> updateProfile({
    String? username,
    String? name,
    String? phone,
    String? avatarUrl,
    dynamic avatarFile,
  }) async {
    final updateData = <String, dynamic>{};
    if (username != null) updateData['username'] = username;
    if (name != null) updateData['name'] = name;
    if (phone != null) updateData['no_wa'] = phone;

    String? errorMessage;

    // 1. Send text fields to backend
    if (updateData.isNotEmpty) {
      final result = await _profileRepo.updateProfile(updateData);
      if (result['success']) {
        state = _fromJson(result['data']);
      } else {
        errorMessage = result['message']?.toString() ?? 'Gagal memperbarui data profil';
      }
    }

    // 2. Upload avatar file if selected
    if (avatarFile != null) {
      final result = await _profileRepo.uploadAvatar(avatarFile);
      if (result['success']) {
        state = _fromJson(result['data']);
      } else {
        final avatarMsg = result['message']?.toString() ?? 'Gagal mengunggah foto profil';
        errorMessage = errorMessage != null ? '$errorMessage. $avatarMsg' : avatarMsg;
      }
    } else if (avatarUrl != null && avatarUrl.isNotEmpty) {
      state = state.copyWith(avatarUrl: avatarUrl);
    }

    if (errorMessage != null) {
      return {'success': false, 'message': errorMessage};
    }
    return {'success': true, 'message': 'Profil berhasil diperbarui'};
  }

  Future<Map<String, dynamic>> uploadAvatar(dynamic avatarFile) async {
    final result = await _profileRepo.uploadAvatar(avatarFile);
    if (result['success'] == true && result['data'] != null) {
      state = _fromJson(result['data']);
    }
    return result;
  }

  Future<Map<String, dynamic>> deactivateAccount() async {
    final result = await _profileRepo.deactivateAccount();
    if (result['success']) {
      state = _defaultUserProfile;
    }
    return result;
  }
}

final userProfileProvider =
    StateNotifierProvider<UserProfileNotifier, UserProfile>(
  (ref) => UserProfileNotifier(ref.watch(profileRepositoryProvider)),
);

final adminProfileProvider =
    StateNotifierProvider<UserProfileNotifier, UserProfile>(
  (ref) => UserProfileNotifier(ref.watch(profileRepositoryProvider)),
);
