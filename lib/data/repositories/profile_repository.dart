import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import '../api/api_client.dart';
import '../../core/storage/secure_storage_helper.dart';
final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return ProfileRepository(apiClient);
});

class ProfileRepository {
  final ApiClient _apiClient;

  ProfileRepository(this._apiClient);

  Future<Map<String, dynamic>> getProfile() async {
    try {
      final response = await _apiClient.dio.get('/user');
      if (response.statusCode == 200) {
        final data = response.data['data'];
        await SafeSecureStorage.write('user_data', jsonEncode(data));
        return {'success': true, 'data': data, 'statusCode': 200};
      }
      return {'success': false, 'message': 'Gagal mengambil profil', 'statusCode': response.statusCode};
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (statusCode != 401) {
        try {
          final cachedRaw = await SafeSecureStorage.read('user_data');
          if (cachedRaw != null && cachedRaw.isNotEmpty) {
            final decoded = jsonDecode(cachedRaw);
            return {
              'success': true,
              'data': decoded,
              'isOffline': true,
              'statusCode': statusCode,
            };
          }
        } catch (_) {}
      }
      final msg = e.response?.data?['message'] ?? e.error?.toString() ?? 'Kesalahan saat mengambil profil';
      return {
        'success': false,
        'statusCode': statusCode,
        'message': msg,
      };
    }
  }

  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> updateData) async {
    try {
      final response = await _apiClient.dio.put('/user', data: updateData);
      if (response.statusCode == 200) {
        final data = response.data['data'];
        await SafeSecureStorage.write('user_data', jsonEncode(data));
        return {'success': true, 'data': data};
      }
      return {'success': false, 'message': response.data?['message'] ?? 'Gagal perbarui profil'};
    } on DioException catch (e) {
      final msg = e.response?.data?['message'] ?? e.error?.toString() ?? 'Kesalahan saat perbarui profil';
      return {'success': false, 'message': msg};
    }
  }

  Future<Map<String, dynamic>> uploadAvatar(dynamic fileInput) async {
    try {
      MultipartFile multipartFile;
      if (fileInput is List<int>) {
        final mimeType = lookupMimeType('avatar.jpg', headerBytes: fileInput) ?? 'image/jpeg';
        final mediaType = MediaType.parse(mimeType);
        final ext = mimeType.contains('png') ? 'png' : 'jpg';
        multipartFile = MultipartFile.fromBytes(
          fileInput,
          filename: 'avatar_${DateTime.now().millisecondsSinceEpoch}.$ext',
          contentType: mediaType,
        );
      } else if (fileInput is String) {
        final mimeType = lookupMimeType(fileInput) ?? 'image/jpeg';
        final mediaType = MediaType.parse(mimeType);
        multipartFile = await MultipartFile.fromFile(
          fileInput,
          filename: fileInput.split('/').last,
          contentType: mediaType,
        );
      } else {
        // XFile or similar
        final bytes = await fileInput.readAsBytes();
        final name = fileInput.name ?? 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final mimeType = lookupMimeType(name, headerBytes: bytes) ?? 'image/jpeg';
        final mediaType = MediaType.parse(mimeType);
        multipartFile = MultipartFile.fromBytes(
          bytes,
          filename: name,
          contentType: mediaType,
        );
      }

      final formData = FormData.fromMap({
        'avatar': multipartFile,
      });

      final response = await _apiClient.dio.post(
        '/user/avatar',
        data: formData,
      );

      if (response.statusCode == 200) {
        final data = response.data['data'];
        await SafeSecureStorage.write('user_data', jsonEncode(data));
        return {'success': true, 'data': data};
      }
      return {'success': false, 'message': response.data?['message'] ?? 'Gagal upload foto profil'};
    } on DioException catch (e) {
      final msg = e.response?.data?['message'] ?? e.error?.toString() ?? 'Kesalahan upload foto';
      return {'success': false, 'message': msg};
    } catch (e) {
      return {'success': false, 'message': 'Gagal upload foto: $e'};
    }
  }

  Future<Map<String, dynamic>> deactivateAccount() async {
    try {
      final response = await _apiClient.dio.post('/user/deactivate');
      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': response.data?['message'] ?? 'Akun berhasil dinonaktifkan'
        };
      }
      return {'success': false, 'message': 'Gagal menonaktifkan akun'};
    } on DioException catch (e) {
      return {'success': false, 'message': e.error?.toString() ?? 'Kesalahan saat menonaktifkan akun'};
    } catch (e) {
      return {'success': false, 'message': 'Gagal menonaktifkan akun: $e'};
    }
  }
}
