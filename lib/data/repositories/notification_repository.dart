import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/cache_service.dart';
import '../api/api_client.dart';
import '../api/network_resilience.dart';
import '../../domain/models/notification_model.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return NotificationRepository(apiClient);
});

class NotificationRepository {
  final ApiClient _apiClient;

  NotificationRepository(this._apiClient);

  List<NotificationModel>? getCachedPage1() {
    final cached = CacheService.getStale(CacheService.notificationsPage1Key());
    if (cached is! List) return null;
    return cached
        .whereType<Map>()
        .map((json) => NotificationModel.safeFromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  Future<void> persistPage1Cache(List<NotificationModel> notifications) async {
    final serialized = notifications.take(20).map((n) => n.toJson()).toList();
    await CacheService.put(
      CacheService.notificationsPage1Key(),
      serialized,
      ttlSeconds: 120,
    );
  }

  Future<Map<String, dynamic>> getNotifications({
    int page = 1,
    int perPage = 15,
    bool forceRefresh = false,
  }) async {
    try {
      final response = await _apiClient.dio.get(
        '/notifications',
        queryParameters: {'page': page, 'per_page': perPage},
        options: forceRefresh
            ? Options(extra: {'bypassOfflineGuard': true})
            : null,
      );
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data['data'] ?? [];
        if (page == 1) {
          await CacheService.put(
            CacheService.notificationsPage1Key(),
            data,
            ttlSeconds: 120,
          );
        }
        final list = data
            .whereType<Map>()
            .map((json) => NotificationModel.safeFromJson(Map<String, dynamic>.from(json)))
            .toList();
        return {
          'success': true,
          'data': list,
          'meta': response.data['meta'],
          'isOffline': false,
        };
      }
      return {'success': false, 'message': 'Gagal mengambil notifikasi'};
    } on DioException catch (e) {
      if (page == 1 && e.response?.statusCode != 401) {
        final cached = getCachedPage1();
        if (cached != null) {
          return {
            'success': true,
            'data': cached,
            'meta': const {'last_page': 1},
            'isOffline': true,
          };
        }
      }
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': e.error?.toString() ?? 'Gagal mengambil notifikasi',
      };
    }
  }

  Future<bool> markAsRead(String id) async {
    try {
      final response = await _apiClient.dio.patch('/notifications/$id/read');
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> markAllAsRead() async {
    try {
      final response = await _apiClient.dio.post('/notifications/read-all');
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> deleteNotification(String id) async {
    try {
      final response = await _apiClient.dio.delete('/notifications/$id');
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
