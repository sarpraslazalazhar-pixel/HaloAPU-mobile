import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/cache_service.dart';
import '../../domain/models/ibadah/quran_models.dart';

final quranRepositoryProvider = Provider<QuranRepository>(
  (ref) => QuranRepository(),
);

class QuranRepository {
  static const String _baseUrl = 'https://equran.id/api/v2';
  static const int maxCachedSurahs = 15;
  static const int _thirtyDaysSeconds = 30 * 24 * 60 * 60;

  static const String _surahListCacheKey = 'quran_surah_list';
  static const String _surahDetailPrefix = 'quran_surah_detail_';
  static const String _lruIndexPrefsKey = 'quran_lru_index';
  static const String _lastReadPrefsKey = 'quran_last_read';
  static const String _bookmarksPrefsKey = 'quran_bookmarks';
  static const String _displaySettingsPrefsKey = 'quran_display_settings';

  final Dio _dio;

  QuranRepository({Dio? dio}) : _dio = dio ?? _createDefaultDio();

  static Dio _createDefaultDio() {
    return Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
      ),
    );
  }

  Future<List<SurahSummary>> getSurahList() async {
    final cached = _parseSurahList(CacheService.get(_surahListCacheKey));
    if (cached.isNotEmpty) {
      return cached;
    }

    try {
      final response = await _dio.get('$_baseUrl/surat');
      final body = response.data;
      if (body is Map && body['data'] is List) {
        final list = _parseSurahList(body['data']);
        if (list.isNotEmpty) {
          await CacheService.put(
            _surahListCacheKey,
            list.map((s) => s.toJson()).toList(),
            ttlSeconds: _thirtyDaysSeconds,
          );
          return list;
        }
      }
      throw StateError('Format daftar surah Al-Qur\'an tidak valid');
    } catch (e) {
      final stale = _parseSurahList(CacheService.getStale(_surahListCacheKey));
      if (stale.isNotEmpty) {
        return stale;
      }
      rethrow;
    }
  }

  Future<SurahDetail> getSurahDetail(int nomor) async {
    final cacheKey = '$_surahDetailPrefix$nomor';
    final cachedRaw = CacheService.get(cacheKey);
    if (cachedRaw is Map) {
      final detail = SurahDetail.fromJson(Map<String, dynamic>.from(cachedRaw));
      await _touchLru(nomor);
      return detail;
    }

    try {
      final response = await _dio.get('$_baseUrl/surat/$nomor');
      final body = response.data;
      if (body is Map && body['data'] is Map) {
        final detail = SurahDetail.fromJson(
          Map<String, dynamic>.from(body['data'] as Map),
        );
        await CacheService.put(
          cacheKey,
          detail.toJson(),
          ttlSeconds: _thirtyDaysSeconds,
        );
        await _touchLru(nomor);
        return detail;
      }
      throw StateError('Format detail surah #$nomor tidak valid');
    } catch (e) {
      final staleRaw = CacheService.getStale(cacheKey);
      if (staleRaw is Map) {
        final detail = SurahDetail.fromJson(
          Map<String, dynamic>.from(staleRaw),
        );
        await _touchLru(nomor);
        return detail;
      }
      rethrow;
    }
  }

  Future<int> getCachedSurahCount() async {
    final prefs = await SharedPreferences.getInstance();
    final lru = prefs.getStringList(_lruIndexPrefsKey) ?? const [];
    return lru.length;
  }

  Future<int> getApproximateCacheBytes() async {
    if (!Hive.isBoxOpen(CacheService.boxName)) {
      return 0;
    }
    final box = Hive.box(CacheService.boxName);
    int totalBytes = 0;

    for (final key in box.keys) {
      final keyStr = key.toString();
      if (keyStr == _surahListCacheKey ||
          keyStr.startsWith(_surahDetailPrefix)) {
        final raw = box.get(key);
        if (raw != null) {
          try {
            totalBytes += utf8.encode(jsonEncode(raw)).length;
          } catch (_) {
            totalBytes += raw.toString().length;
          }
        }
      }
    }
    return totalBytes;
  }

  Future<void> clearSurahCache() async {
    final prefs = await SharedPreferences.getInstance();
    final lru = prefs.getStringList(_lruIndexPrefsKey) ?? const [];
    for (final nomorStr in lru) {
      await CacheService.remove('$_surahDetailPrefix$nomorStr');
    }
    await CacheService.removeByPrefix(_surahDetailPrefix);
    await prefs.remove(_lruIndexPrefsKey);
  }

  Future<QuranLastRead?> getLastRead() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_lastReadPrefsKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return QuranLastRead.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveLastRead(QuranLastRead lastRead) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastReadPrefsKey, jsonEncode(lastRead.toJson()));
  }

  Future<List<QuranBookmark>> getBookmarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_bookmarksPrefsKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => QuranBookmark.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<List<QuranBookmark>> toggleBookmark(QuranBookmark bookmark) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getBookmarks();
    final updated = List<QuranBookmark>.from(current);

    final existingIdx = updated.indexWhere((b) => b.key == bookmark.key);
    if (existingIdx >= 0) {
      updated.removeAt(existingIdx);
    } else {
      updated.insert(0, bookmark);
    }

    await prefs.setString(
      _bookmarksPrefsKey,
      jsonEncode(updated.map((b) => b.toJson()).toList()),
    );
    return updated;
  }

  Future<({double arabicFontSize, bool showLatin, bool showTranslation, bool showTajwid})>
      getDisplaySettings() async {
    const defaults = (
      arabicFontSize: 26.0,
      showLatin: true,
      showTranslation: true,
      showTajwid: true,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_displaySettingsPrefsKey);
      if (raw == null || raw.isEmpty) return defaults;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final rawSize = decoded['arabicFontSize'];
        final fontSize = rawSize is num
            ? rawSize.toDouble().clamp(22.0, 34.0)
            : defaults.arabicFontSize;
        return (
          arabicFontSize: fontSize,
          showLatin: decoded['showLatin'] is bool
              ? decoded['showLatin'] as bool
              : defaults.showLatin,
          showTranslation: decoded['showTranslation'] is bool
              ? decoded['showTranslation'] as bool
              : defaults.showTranslation,
          showTajwid: decoded['showTajwid'] is bool
              ? decoded['showTajwid'] as bool
              : defaults.showTajwid,
        );
      }
    } catch (_) {}
    return defaults;
  }

  Future<void> saveDisplaySettings({
    required double arabicFontSize,
    required bool showLatin,
    required bool showTranslation,
    required bool showTajwid,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _displaySettingsPrefsKey,
        jsonEncode({
          'arabicFontSize': arabicFontSize.clamp(22.0, 34.0),
          'showLatin': showLatin,
          'showTranslation': showTranslation,
          'showTajwid': showTajwid,
        }),
      );
    } catch (_) {
      // Abaikan jika penyimpanan preferensi tidak tersedia.
    }
  }

  Future<void> _touchLru(int nomor) async {
    final prefs = await SharedPreferences.getInstance();
    final lru = List<String>.from(
      prefs.getStringList(_lruIndexPrefsKey) ?? const [],
    );
    final key = nomor.toString();

    lru.remove(key);
    lru.add(key);

    while (lru.length > maxCachedSurahs) {
      final evicted = lru.removeAt(0);
      await CacheService.remove('$_surahDetailPrefix$evicted');
    }

    await prefs.setStringList(_lruIndexPrefsKey, lru);
  }

  List<SurahSummary> _parseSurahList(dynamic raw) {
    if (raw is! List) return [];
    final result = <SurahSummary>[];
    for (final item in raw) {
      if (item is Map) {
        final summary = SurahSummary.fromJson(Map<String, dynamic>.from(item));
        if (summary.nomor > 0) {
          result.add(summary);
        }
      }
    }
    return result;
  }
}
