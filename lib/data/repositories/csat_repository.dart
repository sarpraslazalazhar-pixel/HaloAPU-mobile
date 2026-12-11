import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/cache_service.dart';
import '../api/api_client.dart';
import '../../domain/models/csat_model.dart';

final csatRepositoryProvider = Provider<CsatRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return CsatRepository(apiClient);
});

class CsatRepository {
  final ApiClient _apiClient;

  CsatRepository(this._apiClient);

  Future<List<PendingCsatModel>> getPendingCsat() async {
    try {
      final response = await _apiClient.dio.get('/ratings/pending');
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data['data'] ?? [];
        await CacheService.put(
          CacheService.pendingCsatKey(),
          data,
          ttlSeconds: 300,
        );
        return data
            .whereType<Map>()
            .map((json) => PendingCsatModel.fromJson(Map<String, dynamic>.from(json)))
            .toList();
      }
      return _readCachedPending();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) rethrow;
      return _readCachedPending();
    } catch (_) {
      return _readCachedPending();
    }
  }

  List<PendingCsatModel> _readCachedPending() {
    final cached = CacheService.getStale(CacheService.pendingCsatKey());
    if (cached is! List) return [];
    return cached
        .whereType<Map>()
        .map((json) => PendingCsatModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  Future<List<CsatModel>> getCsatHistory() async {
    try {
      final response = await _apiClient.dio.get('/ratings');
      if (response.statusCode == 200) {
        final List<dynamic> data = response.data['data'] ?? [];
        await CacheService.put(
          CacheService.csatHistoryKey(),
          data,
          ttlSeconds: 300,
        );
        return data
            .whereType<Map>()
            .map((json) => CsatModel.fromJson(Map<String, dynamic>.from(json)))
            .toList();
      }
      return _readCachedHistory();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) rethrow;
      return _readCachedHistory();
    } catch (_) {
      return _readCachedHistory();
    }
  }

  List<CsatModel> _readCachedHistory() {
    final cached = CacheService.getStale(CacheService.csatHistoryKey());
    if (cached is! List) return [];
    return cached
        .whereType<Map>()
        .map((json) => CsatModel.fromJson(Map<String, dynamic>.from(json)))
        .toList();
  }

  Future<bool> submitCsat(String ticketId, int rating, String? comment) async {
    try {
      final response = await _apiClient.dio.post(
        '/tickets/$ticketId/rate',
        data: {
          'rating': rating,
          if (comment != null && comment.isNotEmpty) 'komentar': comment,
        },
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) rethrow;
      return false;
    } catch (_) {
      return false;
    }
  }
}
