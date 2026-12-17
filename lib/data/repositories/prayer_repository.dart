import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/services/cache_service.dart';
import '../../domain/models/ibadah/prayer_schedule_model.dart';

final prayerRepositoryProvider = Provider<PrayerRepository>(
  (ref) => PrayerRepository(),
);

class PrayerRepository {
  static const String _baseUrl = 'https://api.myquran.com/v2';
  static const String _selectedCityPrefsKey = 'ibadah_selected_city';
  static const String _scheduleKeysPrefsKey = 'ibadah_prayer_schedule_keys';
  static const String _citiesCacheKey = 'prayer_cities_all';
  static const String _schedulePrefix = 'prayer_schedule_';
  static const int _thirtyDaysSeconds = 30 * 24 * 60 * 60;
  static const int maxCachedMonths = 2;

  static const List<PrayerCity> _fallbackCities = [
    PrayerCity(id: '1301', lokasi: 'KOTA JAKARTA'),
    PrayerCity(id: '1302', lokasi: 'KAB. KEPULAUAN SERIBU'),
    PrayerCity(id: '1219', lokasi: 'KOTA BANDUNG'),
    PrayerCity(id: '1201', lokasi: 'KAB. BANDUNG'),
    PrayerCity(id: '1221', lokasi: 'KOTA BEKASI'),
    PrayerCity(id: '1203', lokasi: 'KAB. BEKASI'),
    PrayerCity(id: '1222', lokasi: 'KOTA BOGOR'),
    PrayerCity(id: '1204', lokasi: 'KAB. BOGOR'),
    PrayerCity(id: '1225', lokasi: 'KOTA DEPOK'),
    PrayerCity(id: '1107', lokasi: 'KOTA TANGERANG'),
    PrayerCity(id: '1104', lokasi: 'KAB. TANGERANG'),
    PrayerCity(id: '1108', lokasi: 'KOTA TANGERANG SELATAN'),
    PrayerCity(id: '1433', lokasi: 'KOTA SEMARANG'),
    PrayerCity(id: '1434', lokasi: 'KOTA SURAKARTA'),
    PrayerCity(id: '1505', lokasi: 'KOTA YOGYAKARTA'),
    PrayerCity(id: '1504', lokasi: 'KAB. SLEMAN'),
    PrayerCity(id: '1638', lokasi: 'KOTA SURABAYA'),
    PrayerCity(id: '1634', lokasi: 'KOTA MALANG'),
    PrayerCity(id: '1709', lokasi: 'KOTA DENPASAR'),
    PrayerCity(id: '0228', lokasi: 'KOTA MEDAN'),
    PrayerCity(id: '0119', lokasi: 'KOTA BANDA ACEH'),
    PrayerCity(id: '0314', lokasi: 'KOTA PADANG'),
    PrayerCity(id: '0412', lokasi: 'KOTA PEKANBARU'),
    PrayerCity(id: '0816', lokasi: 'KOTA PALEMBANG'),
    PrayerCity(id: '1014', lokasi: 'KOTA BANDAR LAMPUNG'),
    PrayerCity(id: '2012', lokasi: 'KOTA PONTIANAK'),
    PrayerCity(id: '2308', lokasi: 'KOTA BALIKPAPAN'),
    PrayerCity(id: '2310', lokasi: 'KOTA SAMARINDA'),
    PrayerCity(id: '2113', lokasi: 'KOTA BANJARMASIN'),
    PrayerCity(id: '2914', lokasi: 'KOTA MANADO'),
    PrayerCity(id: '2622', lokasi: 'KOTA MAKASSAR'),
  ];

  final Dio _dio;

  PrayerRepository({Dio? dio}) : _dio = dio ?? _createDefaultDio();

  static Dio _createDefaultDio() {
    return Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
      ),
    );
  }

  Future<PrayerCity> getSelectedCity() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_selectedCityPrefsKey);
      if (raw == null || raw.isEmpty) {
        return PrayerCity.defaultJakarta;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final city = PrayerCity.fromJson(Map<String, dynamic>.from(decoded));
        if (city.id.isNotEmpty && city.lokasi.isNotEmpty) {
          return city;
        }
      }
    } catch (_) {}
    return PrayerCity.defaultJakarta;
  }

  Future<void> saveSelectedCity(PrayerCity city) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedCityPrefsKey, jsonEncode(city.toJson()));
  }

  Future<List<PrayerCity>> getCities({String query = ''}) async {
    List<PrayerCity> cities = _parseCities(CacheService.get(_citiesCacheKey));

    if (cities.isEmpty) {
      try {
        final response = await _dio.get('$_baseUrl/sholat/kota/semua');
        final body = response.data;
        if (body is Map && body['data'] is List) {
          cities = _parseCities(body['data']);
          if (cities.isNotEmpty) {
            await CacheService.put(
              _citiesCacheKey,
              cities.map((c) => c.toJson()).toList(),
              ttlSeconds: _thirtyDaysSeconds,
            );
          }
        }
      } catch (_) {
        cities = _parseCities(CacheService.getStale(_citiesCacheKey));
      }
    }

    if (cities.isEmpty) {
      cities = List<PrayerCity>.from(_fallbackCities);
    }

    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return cities;
    }

    return cities.where((city) {
      return city.lokasi.toLowerCase().contains(trimmed) ||
          city.displayName.toLowerCase().contains(trimmed);
    }).toList();
  }

  Future<Map<String, DailyPrayerSchedule>> getMonthlySchedule(
    String cityId,
    int year,
    int month,
  ) async {
    final monthStr = month.toString().padLeft(2, '0');
    final cacheKey = '$_schedulePrefix${cityId}_${year}_$monthStr';

    final cached = _parseScheduleMap(CacheService.get(cacheKey));
    if (cached.isNotEmpty) {
      await _recordAndPruneMonthKey(cacheKey);
      return cached;
    }

    try {
      final response = await _dio.get(
        '$_baseUrl/sholat/jadwal/$cityId/$year/$monthStr',
      );
      final body = response.data;
      if (body is Map && body['data'] is Map) {
        final data = Map<String, dynamic>.from(body['data'] as Map);
        final rawJadwal = data['jadwal'];
        if (rawJadwal is List) {
          final result = <String, DailyPrayerSchedule>{};
          final serialized = <String, Map<String, dynamic>>{};
          for (final item in rawJadwal) {
            if (item is Map) {
              final schedule = DailyPrayerSchedule.fromJson(
                Map<String, dynamic>.from(item),
              );
              if (schedule.dateKey.isNotEmpty) {
                result[schedule.dateKey] = schedule;
                serialized[schedule.dateKey] = schedule.toJson();
              }
            }
          }
          if (result.isNotEmpty) {
            await CacheService.put(
              cacheKey,
              serialized,
              ttlSeconds: _thirtyDaysSeconds,
            );
            await _recordAndPruneMonthKey(cacheKey);
            return result;
          }
        }
      }
      throw StateError('Format jadwal shalat tidak valid');
    } catch (e) {
      final stale = _parseScheduleMap(CacheService.getStale(cacheKey));
      if (stale.isNotEmpty) {
        await _recordAndPruneMonthKey(cacheKey);
        return stale;
      }
      rethrow;
    }
  }

  Future<DailyPrayerSchedule?> getScheduleForDate(
    String cityId,
    DateTime date,
  ) async {
    final dateKey =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    final monthly = await getMonthlySchedule(cityId, date.year, date.month);
    return monthly[dateKey];
  }

  Future<void> _recordAndPruneMonthKey(String activeKey) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = List<String>.from(
      prefs.getStringList(_scheduleKeysPrefsKey) ?? const [],
    );

    keys.remove(activeKey);
    keys.add(activeKey);

    while (keys.length > maxCachedMonths) {
      final evicted = keys.removeAt(0);
      await CacheService.remove(evicted);
    }

    await prefs.setStringList(_scheduleKeysPrefsKey, keys);

    if (Hive.isBoxOpen(CacheService.boxName)) {
      final box = Hive.box(CacheService.boxName);
      final staleExtraKeys = box.keys
          .map((k) => k.toString())
          .where((k) => k.startsWith(_schedulePrefix) && !keys.contains(k))
          .toList();
      for (final extraKey in staleExtraKeys) {
        await CacheService.remove(extraKey);
      }
    }
  }

  List<PrayerCity> _parseCities(dynamic raw) {
    if (raw is! List) return [];
    final cities = <PrayerCity>[];
    for (final item in raw) {
      if (item is Map) {
        final city = PrayerCity.fromJson(Map<String, dynamic>.from(item));
        if (city.id.isNotEmpty && city.lokasi.isNotEmpty) {
          cities.add(city);
        }
      }
    }
    return cities;
  }

  Map<String, DailyPrayerSchedule> _parseScheduleMap(dynamic raw) {
    if (raw is! Map) return {};
    final result = <String, DailyPrayerSchedule>{};
    raw.forEach((key, value) {
      if (value is Map) {
        final schedule = DailyPrayerSchedule.fromJson(
          Map<String, dynamic>.from(value),
        );
        final mapKey = schedule.dateKey.isNotEmpty
            ? schedule.dateKey
            : key.toString();
        result[mapKey] = schedule;
      }
    });
    return result;
  }
}
