import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/models/ibadah/dzikir_item_model.dart';

final dzikirRepositoryProvider = Provider<DzikirRepository>(
  (ref) => DzikirRepository(),
);

class DzikirRepository {
  static const String assetPath = 'assets/data/dzikir_yazid_jawas.json';
  static const String _activeDatePrefsKey = 'ibadah_dzikir_active_date';
  static const String _countsPrefix = 'ibadah_dzikir_counts_';

  static List<DzikirItem>? _singletonItems;

  final AssetBundle? _customBundle;
  List<DzikirItem>? _instanceItems;

  DzikirRepository({AssetBundle? assetBundle}) : _customBundle = assetBundle;

  @visibleForTesting
  static void clearMemoryCacheForTesting() {
    _singletonItems = null;
  }

  Future<List<DzikirItem>> loadItems(DzikirPeriod period) async {
    final allItems = await _loadAllItems();
    return allItems.where((item) => item.appliesTo(period)).toList();
  }

  Future<Map<int, int>> loadDailyCounts(
    DzikirPeriod period, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final todayKey = _formatDateKey(now ?? DateTime.now());
    final activeDate = prefs.getString(_activeDatePrefsKey);

    if (activeDate != todayKey) {
      await _resetAllPeriodsForNewDate(prefs, todayKey);
      return {};
    }

    final raw = prefs.getString('$_countsPrefix${period.name}');
    if (raw == null || raw.isEmpty) {
      return {};
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final result = <int, int>{};
        decoded.forEach((key, value) {
          final id = int.tryParse(key.toString());
          final count = value is int
              ? value
              : int.tryParse(value.toString()) ?? 0;
          if (id != null && count > 0) {
            result[id] = count;
          }
        });
        return result;
      }
    } catch (_) {}

    return {};
  }

  Future<void> saveDailyCounts(
    DzikirPeriod period,
    Map<int, int> counts, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final todayKey = _formatDateKey(now ?? DateTime.now());
    final activeDate = prefs.getString(_activeDatePrefsKey);

    if (activeDate != todayKey) {
      await _resetAllPeriodsForNewDate(prefs, todayKey);
    }

    final encodedMap = <String, int>{};
    counts.forEach((id, count) {
      if (count > 0) {
        encodedMap[id.toString()] = count;
      }
    });

    await prefs.setString(
      '$_countsPrefix${period.name}',
      jsonEncode(encodedMap),
    );
  }

  Future<List<DzikirItem>> _loadAllItems() async {
    if (_customBundle == null && _singletonItems != null) {
      return _singletonItems!;
    }
    if (_customBundle != null && _instanceItems != null) {
      return _instanceItems!;
    }

    final bundle = _customBundle ?? rootBundle;
    final jsonString = await bundle.loadString(assetPath);
    final decoded = jsonDecode(jsonString);
    if (decoded is! List) {
      throw StateError('Dataset dzikir tidak berbentuk list JSON');
    }

    final parsed = decoded
        .whereType<Map>()
        .map((e) => DzikirItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    if (_customBundle == null) {
      _singletonItems = List<DzikirItem>.unmodifiable(parsed);
      return _singletonItems!;
    } else {
      _instanceItems = List<DzikirItem>.unmodifiable(parsed);
      return _instanceItems!;
    }
  }

  Future<void> _resetAllPeriodsForNewDate(
    SharedPreferences prefs,
    String todayKey,
  ) async {
    await prefs.remove('$_countsPrefix${DzikirPeriod.pagi.name}');
    await prefs.remove('$_countsPrefix${DzikirPeriod.petang.name}');
    await prefs.setString(_activeDatePrefsKey, todayKey);
  }

  String _formatDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}
