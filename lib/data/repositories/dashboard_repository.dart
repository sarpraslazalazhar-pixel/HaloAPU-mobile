import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_client.dart';
import '../../core/storage/secure_storage_helper.dart';
import '../../domain/models/ticket_model.dart';
final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  return DashboardRepository(apiClient);
});

class DashboardRepository {
  final ApiClient _apiClient;

  DashboardRepository(this._apiClient);

  Future<Map<String, dynamic>?> getCachedDashboardData() async {
    try {
      final cached = await SafeSecureStorage.read('dashboard_cache');
      if (cached == null || cached.isEmpty) return null;
      final data = jsonDecode(cached);
      return {
        'success': true,
        'isOffline': false,
        'isCached': true,
        'stats': _parseStats(data['stats']),
        'recentTickets': _parseTickets(data['recentTickets']),
        'assignedToMe': _parseTickets(data['assignedToMe']),
      };
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> getDashboardData({bool forceRefresh = false}) async {
    try {
      final response = await _apiClient.dio.get(
        '/dashboard',
        options: Options(
          receiveTimeout: const Duration(seconds: 14),
          sendTimeout: const Duration(seconds: 14),
          extra: forceRefresh ? {'bypassOfflineGuard': true} : null,
        ),
      );

      if (response.statusCode == 200) {
        final data = response.data['data'];

        // Save successful fetch to local cache for instant offline fallback
        await _saveCache(data);

        final tickets = _parseTickets(data['recentTickets']);
        final stats = _parseStats(data['stats']);

        return {
          'success': true,
          'statusCode': 200,
          'isOffline': false,
          'stats': stats,
          'recentTickets': tickets,
          'assignedToMe': _parseTickets(data['assignedToMe']),
        };
      }
      if (response.statusCode == 401) {
        return {
          'success': false,
          'statusCode': 401,
          'isOffline': false,
          'message': 'Sesi Anda telah berakhir. Silakan login kembali.',
          'stats': _defaultStats(),
          'recentTickets': <TicketModel>[],
          'assignedToMe': <TicketModel>[],
        };
      }
      final fallback = await _fallbackFromCache('Gagal mengambil data dari server (${response.statusCode})');
      fallback['statusCode'] = response.statusCode;
      return fallback;
    } on DioException catch (e) {
      final errorMsg = e.error?.toString() ?? e.message ?? 'Tidak dapat terhubung ke server';
      if (e.response?.statusCode == 401) {
        return {
          'success': false,
          'statusCode': 401,
          'isOffline': false,
          'message': errorMsg,
          'stats': _defaultStats(),
          'recentTickets': <TicketModel>[],
          'assignedToMe': <TicketModel>[],
        };
      }
      final fallback = await _fallbackFromCache(errorMsg);
      fallback['statusCode'] = e.response?.statusCode;
      return fallback;
    } catch (e) {
      final fallback = await _fallbackFromCache('Terjadi kesalahan: $e');
      fallback['statusCode'] = null;
      return fallback;
    }
  }

  List<TicketModel> _parseTickets(dynamic rawTickets) {
    if (rawTickets is! List) return [];
    final List<TicketModel> list = [];
    for (final t in rawTickets) {
      try {
        if (t is Map) {
          list.add(TicketModel.safeFromJson(Map<String, dynamic>.from(t)));
        }
      } catch (_) {}
    }
    return list;
  }

  Map<String, int> _parseStats(dynamic raw) {
    if (raw is! Map) return _defaultStats();
    return {
      'menunggu': _toInt(raw['menunggu']),
      'diproses': _toInt(raw['diproses']),
      'selesai': _toInt(raw['selesai']),
      'ditolak': _toInt(raw['ditolak']),
      'aktif': _toInt(raw['aktif']),
    };
  }

  int _toInt(dynamic val) {
    if (val == null) return 0;
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? 0;
    return 0;
  }

  Map<String, int> _defaultStats() {
    return {
      'menunggu': 0,
      'diproses': 0,
      'selesai': 0,
      'ditolak': 0,
      'aktif': 0,
    };
  }

  Future<void> _saveCache(dynamic data) async {
    try {
      await SafeSecureStorage.write('dashboard_cache', jsonEncode(data));
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _fallbackFromCache(String reason) async {
    try {
      final cached = await SafeSecureStorage.read('dashboard_cache');
      if (cached != null) {
        final data = jsonDecode(cached);
        final tickets = _parseTickets(data['recentTickets']);
        final stats = _parseStats(data['stats']);
        return {
          'success': true,
          'isOffline': true,
          'message': reason,
          'stats': stats,
          'recentTickets': tickets,
          'assignedToMe': _parseTickets(data['assignedToMe']),
        };
      }
    } catch (_) {}

    // Clean initial fallback if never connected before
    return {
      'success': true,
      'isOffline': true,
      'message': reason,
      'stats': _defaultStats(),
      'recentTickets': <TicketModel>[],
      'assignedToMe': <TicketModel>[],
    };
  }
}
