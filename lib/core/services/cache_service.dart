import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

/// Metadata hasil pembacaan cache lokal beserta stempel waktu dan status kesegarannya.
class CacheEntryMeta {
  final dynamic data;
  final DateTime cachedAt;
  final bool isFresh;

  const CacheEntryMeta({
    required this.data,
    required this.cachedAt,
    required this.isFresh,
  });
}

/// Layanan caching untuk menyimpan dan mengelola cache respons API lokal menggunakan Hive.
class CacheService {
  /// Nama Hive box untuk cache API
  static const String boxName = 'api_cache';

  /// Retensi default untuk fallback saat perangkat offline (7 hari).
  static const int defaultMaxRetentionSeconds = 7 * 24 * 60 * 60;

  /// Retensi panjang untuk data referensi seperti katalog layanan & jadwal ibadah (30 hari).
  static const int catalogMaxRetentionSeconds = 30 * 24 * 60 * 60;

  /// Batas entri cache agar kapasitas penyimpanan perangkat tetap ringan.
  static const int maxCacheEntries = 250;

  /// Membuka dan menginisialisasi Hive box untuk cache API.
  static Future<void> init() async {
    try {
      if (!Hive.isBoxOpen(boxName)) {
        await Hive.openBox(boxName);
      }
    } catch (e) {
      debugPrint('CacheService init error: $e');
    }
  }

  /// Mendapatkan instance box Hive yang sudah terbuka.
  static Future<Box> _getBox() async {
    if (Hive.isBoxOpen(boxName)) {
      return Hive.box(boxName);
    }
    return await Hive.openBox(boxName);
  }

  /// Menyimpan data respons ke dalam cache dengan batas kesegaran [ttlSeconds]
  /// serta batas retensi fallback offline [maxRetentionSeconds] (default: 7 hari).
  static Future<void> put(
    String key,
    dynamic data, {
    int ttlSeconds = 300,
    int? maxRetentionSeconds,
  }) async {
    try {
      final box = await _getBox();
      final effectiveRetention = maxRetentionSeconds ??
          (ttlSeconds > defaultMaxRetentionSeconds
              ? ttlSeconds
              : defaultMaxRetentionSeconds);

      final entry = <String, dynamic>{
        'data': jsonEncode(data),
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'ttl': ttlSeconds,
        'retention': effectiveRetention,
      };
      await box.put(key, entry);
      await _trimIfOversized(box);
    } catch (e) {
      debugPrint('CacheService put error for key "$key": $e');
    }
  }

  /// Mengambil data beserta metadata waktu simpan dan status kesegaran.
  /// Jika [allowStale] bernilai `true` (default), tetap mengembalikan data
  /// selama masih dalam masa retensi offline.
  static CacheEntryMeta? getWithMeta(String key, {bool allowStale = true}) {
    try {
      if (!Hive.isBoxOpen(boxName)) return null;
      final box = Hive.box(boxName);
      final raw = box.get(key);
      if (raw == null) return null;

      final entry = _parseEntry(raw);
      if (entry == null) return null;

      final int timestamp = entry['timestamp'] as int? ?? 0;
      final int ttl = entry['ttl'] as int? ?? 0;
      final int retention = entry['retention'] as int? ??
          (ttl > defaultMaxRetentionSeconds ? ttl : defaultMaxRetentionSeconds);
      final int now = DateTime.now().millisecondsSinceEpoch;
      final int ageMs = now - timestamp;

      final bool isFresh = ageMs <= ttl * 1000;
      if (!isFresh && (!allowStale || ageMs > retention * 1000)) {
        return null;
      }

      final decoded = _decodeData(entry['data']);
      if (decoded == null) return null;

      return CacheEntryMeta(
        data: decoded,
        cachedAt: DateTime.fromMillisecondsSinceEpoch(timestamp),
        isFresh: isFresh,
      );
    } catch (e) {
      debugPrint('CacheService getWithMeta error for key "$key": $e');
      return null;
    }
  }

  /// Mengambil data dari cache jika ada dan belum kedaluwarsa.
  static dynamic get(String key) =>
      getWithMeta(key, allowStale: false)?.data;

  /// Mengambil data dari cache meskipun masa segar [ttl] sudah lewat,
  /// selama masih berada dalam batas retensi offline.
  static dynamic getStale(String key) =>
      getWithMeta(key, allowStale: true)?.data;

  /// Menghapus entri cache spesifik berdasarkan [key].
  static Future<void> remove(String key) async {
    try {
      final box = await _getBox();
      await box.delete(key);
    } catch (e) {
      debugPrint('CacheService remove error for key "$key": $e');
    }
  }

  /// Menghapus semua entri cache yang memiliki key dengan awalan [prefix].
  static Future<void> removeByPrefix(String prefix) async {
    try {
      final box = await _getBox();
      final keysToRemove = box.keys
          .where((k) => k.toString().startsWith(prefix))
          .toList();
      if (keysToRemove.isNotEmpty) {
        await box.deleteAll(keysToRemove);
      }
    } catch (e) {
      debugPrint('CacheService removeByPrefix error for prefix "$prefix": $e');
    }
  }

  /// Membersihkan entri cache yang rusak atau sudah melewati batas retensi offline
  /// (tanpa menghapus data segar/stale yang dibutuhkan saat offline).
  static Future<void> cleanup() async {
    try {
      final box = await _getBox();
      final now = DateTime.now().millisecondsSinceEpoch;
      final keysToDelete = <dynamic>[];

      for (var key in box.keys) {
        final raw = box.get(key);
        if (raw == null) {
          keysToDelete.add(key);
          continue;
        }
        final entry = _parseEntry(raw);
        if (entry == null) {
          keysToDelete.add(key);
          continue;
        }
        final int timestamp = entry['timestamp'] as int? ?? 0;
        final int ttl = entry['ttl'] as int? ?? 0;
        final int retention = entry['retention'] as int? ??
            (ttl > defaultMaxRetentionSeconds ? ttl : defaultMaxRetentionSeconds);
        if (now - timestamp > retention * 1000) {
          keysToDelete.add(key);
        }
      }

      if (keysToDelete.isNotEmpty) {
        await box.deleteAll(keysToDelete);
      }
      await _trimIfOversized(box);
    } catch (e) {
      debugPrint('CacheService cleanup error: $e');
    }
  }

  static Future<void> _trimIfOversized(Box box) async {
    if (box.length <= maxCacheEntries) return;

    final timedKeys = <({dynamic key, int timestamp})>[];
    for (final key in box.keys) {
      final keyStr = key.toString();
      // Pertahankan data referensi layanan dan form serta ibadah saat pemangkasan
      if (keyStr == servicesKey() ||
          keyStr.startsWith('form_fields_') ||
          keyStr.startsWith('prayer_') ||
          keyStr.startsWith('quran_')) {
        continue;
      }
      final entry = _parseEntry(box.get(key));
      final ts = entry?['timestamp'] as int? ?? 0;
      timedKeys.add((key: key, timestamp: ts));
    }

    if (timedKeys.isEmpty) return;
    timedKeys.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final overflow = box.length - maxCacheEntries;
    final toRemove = timedKeys.take(overflow).map((e) => e.key).toList();
    if (toRemove.isNotEmpty) {
      await box.deleteAll(toRemove);
    }
  }

  /// Mengosongkan seluruh isi kotak cache.
  static Future<void> clear() async {
    try {
      if (!Hive.isBoxOpen(boxName)) return;
      final box = Hive.box(boxName);
      await box.clear();
    } catch (e) {
      debugPrint('CacheService clear error: $e');
    }
  }

  /// Menghasilkan cache key untuk query daftar tiket berdasarkan filter.
  static String ticketListKey({
    String? tab,
    String? loanStage,
    String? facilityType,
    String? facilityStage,
    String? status,
    String? search,
    int page = 1,
  }) {
    final cleanTab = tab ?? 'all';
    final cleanStage = loanStage ?? 'none';
    final cleanFacType = facilityType ?? 'all';
    final cleanFacStage = facilityStage ?? 'all';
    final cleanStatus = status ?? 'all';
    final cleanSearch = search?.trim() ?? '';
    return 'ticket_list_tab_${cleanTab}_stage_${cleanStage}_ftype_${cleanFacType}_fstage_${cleanFacStage}_status_${cleanStatus}_search_${cleanSearch}_page_$page';
  }

  /// Menghasilkan cache key kanonik untuk detail tiket (tanda '-' diseragamkan).
  static String ticketDetailKey(String id) =>
      'ticket_detail_${id.replaceAll('-', '')}';

  /// Menghasilkan cache key untuk katalog layanan.
  static String servicesKey() => 'services_catalog';

  /// Menghasilkan cache key untuk dynamic form fields berdasarkan [subUnitId].
  static String formFieldsKey(int subUnitId) => 'form_fields_$subUnitId';

  static String monitorAssetsKey() => 'monitor_assets';

  static String monitorCalendarKey() => 'monitor_calendar';

  static String notificationsPage1Key() => 'notifications_page_1';

  static String pendingCsatKey() => 'csat_pending';

  static String csatHistoryKey() => 'csat_history';

  /// Helper untuk memparsing entri cache menjadi `Map<String, dynamic>`.
  static Map<String, dynamic>? _parseEntry(dynamic raw) {
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    } else if (raw is String) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return null;
  }

  /// Helper untuk men-decode JSON data string menjadi objek aslinya.
  static dynamic _decodeData(dynamic rawData) {
    if (rawData is String) {
      try {
        return jsonDecode(rawData);
      } catch (_) {
        return rawData;
      }
    }
    return rawData;
  }
}
