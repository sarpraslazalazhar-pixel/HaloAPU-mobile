import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/cache_service.dart';
import '../api/api_client.dart';
import '../api/network_resilience.dart';

final monitorRepositoryProvider = Provider<MonitorRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return MonitorRepository(apiClient);
});

class MonitorRepository {
  final ApiClient _apiClient;

  MonitorRepository(this._apiClient);

  ({List<dynamic> data, DateTime cachedAt, bool isFresh})? getCachedAssets() {
    final meta = CacheService.getWithMeta(CacheService.monitorAssetsKey());
    if (meta == null || meta.data is! List) return null;
    return (
      data: List<dynamic>.from(meta.data as List),
      cachedAt: meta.cachedAt,
      isFresh: meta.isFresh,
    );
  }

  ({List<dynamic> data, DateTime cachedAt, bool isFresh})? getCachedCalendar() {
    final meta = CacheService.getWithMeta(CacheService.monitorCalendarKey());
    if (meta == null || meta.data is! List) return null;
    return (
      data: List<dynamic>.from(meta.data as List),
      cachedAt: meta.cachedAt,
      isFresh: meta.isFresh,
    );
  }

  Future<Map<String, dynamic>> getAssets({bool forceRefresh = false}) async {
    try {
      final response = await _apiClient.dio.get(
        '/monitor/assets',
        options: forceRefresh
            ? Options(extra: {'bypassOfflineGuard': true})
            : null,
      );
      if (response.statusCode == 200) {
        final data = response.data['data'];
        if (data is List) {
          await CacheService.put(
            CacheService.monitorAssetsKey(),
            data,
            ttlSeconds: 120,
          );
        }
        return {
          'success': true,
          'data': data,
          'isOffline': false,
          'cachedAt': DateTime.now(),
        };
      }
      return {'success': false, 'message': 'Gagal mengambil data aset'};
    } on DioException catch (e) {
      if (e.response?.statusCode != 401) {
        final cached = getCachedAssets();
        if (cached != null) {
          return {
            'success': true,
            'data': cached.data,
            'isOffline': true,
            'cachedAt': cached.cachedAt,
          };
        }
      }
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': e.error?.toString() ?? 'Kesalahan saat mengambil data aset',
      };
    }
  }

  Future<Map<String, dynamic>> getCalendar({bool forceRefresh = false}) async {
    try {
      final response = await _apiClient.dio.get(
        '/monitor/calendar',
        options: forceRefresh
            ? Options(extra: {'bypassOfflineGuard': true})
            : null,
      );
      if (response.statusCode == 200) {
        final data = response.data['data'];
        if (data is List) {
          await CacheService.put(
            CacheService.monitorCalendarKey(),
            data,
            ttlSeconds: 300,
          );
        }
        return {
          'success': true,
          'data': data,
          'isOffline': false,
          'cachedAt': DateTime.now(),
        };
      }
      return {'success': false, 'message': 'Gagal mengambil jadwal'};
    } on DioException catch (e) {
      if (e.response?.statusCode != 401) {
        final cached = getCachedCalendar();
        if (cached != null) {
          return {
            'success': true,
            'data': cached.data,
            'isOffline': true,
            'cachedAt': cached.cachedAt,
          };
        }
      }
      return {
        'success': false,
        'statusCode': e.response?.statusCode,
        'isNetworkError': NetworkResilience.isNetworkFailure(e),
        'message': e.error?.toString() ?? 'Kesalahan saat mengambil jadwal',
      };
    }
  }
}
