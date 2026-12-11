import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/domain/models/monitor_asset_model.dart';
import 'package:halo_apu_mobile/domain/models/monitor_calendar_model.dart';
import 'package:halo_apu_mobile/data/repositories/monitor_repository.dart';

class MonitorState {
  final AsyncValue<List<MonitorAssetModel>> assets;
  final AsyncValue<List<MonitorCalendarModel>> calendar;
  final bool isOffline;
  final DateTime? lastUpdatedAt;

  MonitorState({
    required this.assets,
    required this.calendar,
    this.isOffline = false,
    this.lastUpdatedAt,
  });

  MonitorState copyWith({
    AsyncValue<List<MonitorAssetModel>>? assets,
    AsyncValue<List<MonitorCalendarModel>>? calendar,
    bool? isOffline,
    DateTime? lastUpdatedAt,
  }) {
    return MonitorState(
      assets: assets ?? this.assets,
      calendar: calendar ?? this.calendar,
      isOffline: isOffline ?? this.isOffline,
      lastUpdatedAt: lastUpdatedAt ?? this.lastUpdatedAt,
    );
  }
}

class MonitorNotifier extends StateNotifier<MonitorState> {
  final MonitorRepository _repository;

  MonitorNotifier(this._repository)
      : super(MonitorState(
          assets: const AsyncValue.loading(),
          calendar: const AsyncValue.loading(),
        )) {
    loadData();
  }

  Future<void> loadData({bool forceRefresh = false}) async {
    final cachedAssets = _repository.getCachedAssets();
    final cachedCalendar = _repository.getCachedCalendar();

    final hasCachedAssets = cachedAssets != null;
    final hasCachedCalendar = cachedCalendar != null;

    state = state.copyWith(
      assets: hasCachedAssets
          ? AsyncValue.data(
              cachedAssets.data
                  .whereType<Map>()
                  .map((e) => MonitorAssetModel.fromJson(Map<String, dynamic>.from(e)))
                  .toList(),
            )
          : (state.assets.hasValue ? state.assets : const AsyncValue.loading()),
      calendar: hasCachedCalendar
          ? AsyncValue.data(
              cachedCalendar.data
                  .whereType<Map>()
                  .map((e) => MonitorCalendarModel.fromJson(Map<String, dynamic>.from(e)))
                  .toList(),
            )
          : (state.calendar.hasValue ? state.calendar : const AsyncValue.loading()),
      lastUpdatedAt: cachedAssets?.cachedAt ?? cachedCalendar?.cachedAt ?? state.lastUpdatedAt,
    );

    final results = await Future.wait([
      _repository.getAssets(forceRefresh: forceRefresh),
      _repository.getCalendar(forceRefresh: forceRefresh),
    ]);

    if (!mounted) return;
    final assetsResult = results[0];
    final calendarResult = results[1];

    AsyncValue<List<MonitorAssetModel>> nextAssets = state.assets;
    bool assetsOffline = false;
    DateTime? latestAt = state.lastUpdatedAt;

    if (assetsResult['success'] == true && assetsResult['data'] is List) {
      final list = (assetsResult['data'] as List)
          .whereType<Map>()
          .map((e) => MonitorAssetModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      nextAssets = AsyncValue.data(list);
      assetsOffline = assetsResult['isOffline'] == true;
      latestAt = assetsResult['cachedAt'] as DateTime? ?? latestAt;
    } else if (!state.assets.hasValue) {
      nextAssets = AsyncValue.error(
        assetsResult['message'] ?? 'Gagal mengambil data aset',
        StackTrace.current,
      );
    } else {
      assetsOffline = true;
    }

    AsyncValue<List<MonitorCalendarModel>> nextCalendar = state.calendar;
    bool calendarOffline = false;

    if (calendarResult['success'] == true && calendarResult['data'] is List) {
      final list = (calendarResult['data'] as List)
          .whereType<Map>()
          .map((e) => MonitorCalendarModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      nextCalendar = AsyncValue.data(list);
      calendarOffline = calendarResult['isOffline'] == true;
      latestAt ??= calendarResult['cachedAt'] as DateTime?;
    } else if (!state.calendar.hasValue) {
      nextCalendar = AsyncValue.error(
        calendarResult['message'] ?? 'Gagal mengambil jadwal',
        StackTrace.current,
      );
    } else {
      calendarOffline = true;
    }

    state = state.copyWith(
      assets: nextAssets,
      calendar: nextCalendar,
      isOffline: assetsOffline || calendarOffline,
      lastUpdatedAt: latestAt,
    );
  }

  Future<void> refresh() => loadData(forceRefresh: true);
}

final monitorProvider = StateNotifierProvider<MonitorNotifier, MonitorState>((ref) {
  return MonitorNotifier(ref.watch(monitorRepositoryProvider));
});
