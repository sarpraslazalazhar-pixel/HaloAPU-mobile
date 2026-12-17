import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/data/repositories/dzikir_repository.dart';
import 'package:halo_apu_mobile/data/repositories/prayer_repository.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/dzikir_item_model.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/prayer_provider.dart';

class DzikirTapOutcome {
  final bool incremented;
  final bool isMilestone;
  final bool justCompleted;

  const DzikirTapOutcome({
    this.incremented = false,
    this.isMilestone = false,
    this.justCompleted = false,
  });
}

class DzikirState {
  final DzikirPeriod period;
  final DailyPrayerSchedule? todaySchedule;
  final List<DzikirItem> items;
  final Map<int, int> counts;
  final int currentIndex;
  final bool isLoading;
  final String? errorMessage;
  final double arabicFontSize;
  final bool showLatin;
  final bool showTranslation;
  final bool showReferenceAndVirtue;
  final bool hapticsEnabled;
  final bool autoAdvance;

  const DzikirState({
    required this.period,
    this.todaySchedule,
    this.items = const [],
    this.counts = const {},
    this.currentIndex = 0,
    this.isLoading = true,
    this.errorMessage,
    this.arabicFontSize = 26.0,
    this.showLatin = true,
    this.showTranslation = true,
    this.showReferenceAndVirtue = true,
    this.hapticsEnabled = true,
    this.autoAdvance = true,
  });

  factory DzikirState.initial({
    DateTime? now,
    DailyPrayerSchedule? todaySchedule,
  }) {
    final current = now ?? DateTime.now();
    return DzikirState(
      period: resolveDzikirPeriodForSchedule(current, schedule: todaySchedule),
      todaySchedule: todaySchedule,
      isLoading: true,
    );
  }

  DzikirItem? get currentItem {
    if (items.isEmpty || currentIndex < 0 || currentIndex >= items.length) {
      return null;
    }
    return items[currentIndex];
  }

  int countFor(int id) => counts[id] ?? 0;

  bool isItemDone(DzikirItem item) => countFor(item.id) >= item.targetCount;

  int get completedCount => items.where(isItemDone).length;

  bool get isAllCompleted => items.isNotEmpty && completedCount == items.length;

  double get sessionProgress =>
      items.isEmpty ? 0.0 : (completedCount / items.length).clamp(0.0, 1.0);

  DzikirState copyWith({
    DzikirPeriod? period,
    DailyPrayerSchedule? todaySchedule,
    bool clearTodaySchedule = false,
    List<DzikirItem>? items,
    Map<int, int>? counts,
    int? currentIndex,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    double? arabicFontSize,
    bool? showLatin,
    bool? showTranslation,
    bool? showReferenceAndVirtue,
    bool? hapticsEnabled,
    bool? autoAdvance,
  }) {
    return DzikirState(
      period: period ?? this.period,
      todaySchedule:
          clearTodaySchedule ? null : (todaySchedule ?? this.todaySchedule),
      items: items ?? this.items,
      counts: counts ?? this.counts,
      currentIndex: currentIndex ?? this.currentIndex,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      arabicFontSize: arabicFontSize ?? this.arabicFontSize,
      showLatin: showLatin ?? this.showLatin,
      showTranslation: showTranslation ?? this.showTranslation,
      showReferenceAndVirtue:
          showReferenceAndVirtue ?? this.showReferenceAndVirtue,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      autoAdvance: autoAdvance ?? this.autoAdvance,
    );
  }
}

class DzikirNotifier extends StateNotifier<DzikirState> {
  final DzikirRepository _repository;
  final PrayerRepository? _prayerRepository;
  final DateTime Function() _nowProvider;
  Timer? _persistTimer;
  bool _hasManualPeriodSelection = false;

  DzikirNotifier(
    this._repository, {
    PrayerRepository? prayerRepository,
    DailyPrayerSchedule? initialSchedule,
    DateTime Function()? nowProvider,
    bool autoLoad = true,
  })  : _prayerRepository = prayerRepository,
        _nowProvider = nowProvider ?? DateTime.now,
        super(
          DzikirState.initial(
            now: (nowProvider ?? DateTime.now)(),
            todaySchedule: initialSchedule,
          ),
        ) {
    if (autoLoad) {
      Future.microtask(() => _loadInitialWithPrayerSchedule());
    }
  }

  Future<void> _loadInitialWithPrayerSchedule() async {
    await loadPeriod(state.period);
    if (!mounted) return;
    await _syncScheduleAndPeriod(forceResetManual: false);
  }

  Future<void> syncPeriodWithCurrentTime({
    DailyPrayerSchedule? latestSchedule,
  }) async {
    await _syncScheduleAndPeriod(
      overrideSchedule: latestSchedule,
      forceResetManual: true,
    );
  }

  Future<void> _syncScheduleAndPeriod({
    DailyPrayerSchedule? overrideSchedule,
    required bool forceResetManual,
  }) async {
    if (!mounted) return;
    if (forceResetManual) {
      _hasManualPeriodSelection = false;
    }

    var resolvedSchedule = overrideSchedule ?? state.todaySchedule;
    if (resolvedSchedule == null && _prayerRepository != null) {
      try {
        final now = _nowProvider();
        final city = await _prayerRepository.getSelectedCity();
        resolvedSchedule = await _prayerRepository.getScheduleForDate(
          city.id,
          now,
        );
      } catch (_) {
        // Offline / tanpa jadwal shalat tersimpan tetap lanjut dengan fallback jam.
      }
    }

    if (!mounted) return;
    if (resolvedSchedule != null) {
      state = state.copyWith(todaySchedule: resolvedSchedule);
    }

    if (_hasManualPeriodSelection) return;
    final expectedPeriod = resolveDzikirPeriodForSchedule(
      _nowProvider(),
      schedule: resolvedSchedule ?? state.todaySchedule,
    );
    if (expectedPeriod != state.period) {
      await loadPeriod(expectedPeriod);
    }
  }

  Future<void> loadPeriod(DzikirPeriod period) async {
    if (!mounted) return;
    await _flushPendingSave();
    if (!mounted) return;

    state = state.copyWith(
      period: period,
      isLoading: true,
      currentIndex: 0,
      clearError: true,
    );

    try {
      final results = await Future.wait([
        _repository.loadItems(period),
        _repository.loadDailyCounts(period, now: _nowProvider()),
      ]);
      if (!mounted) return;

      final items = results[0] as List<DzikirItem>;
      final counts = results[1] as Map<int, int>;
      state = state.copyWith(
        period: period,
        items: items,
        counts: Map<int, int>.from(counts),
        currentIndex: 0,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat bacaan dzikir: $e',
      );
    }
  }

  void switchPeriod(DzikirPeriod period) {
    _hasManualPeriodSelection = true;
    if (state.period == period && state.items.isNotEmpty) return;
    loadPeriod(period);
  }

  void setCurrentIndex(int index) {
    if (!mounted || state.items.isEmpty) return;
    final clamped = index.clamp(0, state.items.length - 1);
    if (clamped != state.currentIndex) {
      state = state.copyWith(currentIndex: clamped);
    }
  }

  DzikirTapOutcome incrementCurrent() {
    final item = state.currentItem;
    if (item == null) return const DzikirTapOutcome();

    final current = state.countFor(item.id);
    if (current >= item.targetCount) {
      return const DzikirTapOutcome();
    }

    final nextCount = current + 1;
    final updatedCounts = Map<int, int>.from(state.counts);
    updatedCounts[item.id] = nextCount;
    state = state.copyWith(counts: updatedCounts);

    _scheduleDebouncedSave();

    return DzikirTapOutcome(
      incremented: true,
      isMilestone: DzikirItem.isMilestone(nextCount, item.targetCount),
      justCompleted: nextCount == item.targetCount,
    );
  }

  DzikirTapOutcome completeCurrentWithFingers() {
    final item = state.currentItem;
    if (item == null) return const DzikirTapOutcome();

    final current = state.countFor(item.id);
    if (current >= item.targetCount) {
      return const DzikirTapOutcome();
    }

    final updatedCounts = Map<int, int>.from(state.counts);
    updatedCounts[item.id] = item.targetCount;
    state = state.copyWith(counts: updatedCounts);

    _scheduleDebouncedSave();

    return const DzikirTapOutcome(
      incremented: true,
      isMilestone: true,
      justCompleted: true,
    );
  }

  void resetCurrentItem() {
    final item = state.currentItem;
    if (item == null) return;
    final updatedCounts = Map<int, int>.from(state.counts);
    updatedCounts[item.id] = 0;
    state = state.copyWith(counts: updatedCounts);
    _scheduleDebouncedSave();
  }

  void setArabicFontSize(double size) {
    state = state.copyWith(arabicFontSize: size.clamp(22.0, 34.0));
  }

  void toggleLatin(bool value) {
    state = state.copyWith(showLatin: value);
  }

  void toggleTranslation(bool value) {
    state = state.copyWith(showTranslation: value);
  }

  void toggleReferenceAndVirtue(bool value) {
    state = state.copyWith(showReferenceAndVirtue: value);
  }

  void toggleHaptics() {
    state = state.copyWith(hapticsEnabled: !state.hapticsEnabled);
  }

  void toggleAutoAdvance() {
    state = state.copyWith(autoAdvance: !state.autoAdvance);
  }

  void _scheduleDebouncedSave() {
    _persistTimer?.cancel();
    final period = state.period;
    final snapshot = Map<int, int>.from(state.counts);
    _persistTimer = Timer(const Duration(milliseconds: 400), () {
      _repository.saveDailyCounts(period, snapshot, now: _nowProvider());
    });
  }

  Future<void> _flushPendingSave() async {
    if (_persistTimer?.isActive ?? false) {
      _persistTimer?.cancel();
      await _repository.saveDailyCounts(
        state.period,
        Map<int, int>.from(state.counts),
        now: _nowProvider(),
      );
    }
  }

  @override
  void dispose() {
    if (_persistTimer?.isActive ?? false) {
      _persistTimer?.cancel();
      _repository.saveDailyCounts(
        state.period,
        Map<int, int>.from(state.counts),
        now: _nowProvider(),
      );
    }
    super.dispose();
  }
}

final dzikirProvider =
    StateNotifierProvider<DzikirNotifier, DzikirState>((ref) {
  return DzikirNotifier(
    ref.watch(dzikirRepositoryProvider),
    prayerRepository: ref.watch(prayerRepositoryProvider),
    initialSchedule: ref.read(prayerProvider).todaySchedule,
  );
});
