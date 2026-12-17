import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/services/prayer_location_service.dart';
import 'package:halo_apu_mobile/data/repositories/prayer_repository.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';

class PrayerState {
  final PrayerCity selectedCity;
  final DateTime selectedDate;
  final DailyPrayerSchedule? todaySchedule;
  final DailyPrayerSchedule? tomorrowSchedule;
  final DailyPrayerSchedule? selectedSchedule;
  final DateTime now;
  final bool isLoading;
  final bool isDetectingLocation;
  final String? errorMessage;

  const PrayerState({
    this.selectedCity = PrayerCity.defaultJakarta,
    required this.selectedDate,
    this.todaySchedule,
    this.tomorrowSchedule,
    this.selectedSchedule,
    required this.now,
    this.isLoading = false,
    this.isDetectingLocation = false,
    this.errorMessage,
  });

  factory PrayerState.initial({DateTime? now}) {
    final current = now ?? DateTime.now();
    return PrayerState(
      selectedCity: PrayerCity.defaultJakarta,
      selectedDate: DateTime(current.year, current.month, current.day),
      now: current,
      isLoading: true,
    );
  }

  NextPrayerInfo? get nextPrayer {
    final schedule = todaySchedule;
    if (schedule == null) return null;
    return schedule.computeNextPrayer(now, tomorrow: tomorrowSchedule);
  }

  bool get isViewingToday {
    return selectedDate.year == now.year &&
        selectedDate.month == now.month &&
        selectedDate.day == now.day;
  }

  PrayerState copyWith({
    PrayerCity? selectedCity,
    DateTime? selectedDate,
    DailyPrayerSchedule? todaySchedule,
    bool clearTodaySchedule = false,
    DailyPrayerSchedule? tomorrowSchedule,
    bool clearTomorrowSchedule = false,
    DailyPrayerSchedule? selectedSchedule,
    bool clearSelectedSchedule = false,
    DateTime? now,
    bool? isLoading,
    bool? isDetectingLocation,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PrayerState(
      selectedCity: selectedCity ?? this.selectedCity,
      selectedDate: selectedDate ?? this.selectedDate,
      todaySchedule:
          clearTodaySchedule ? null : (todaySchedule ?? this.todaySchedule),
      tomorrowSchedule: clearTomorrowSchedule
          ? null
          : (tomorrowSchedule ?? this.tomorrowSchedule),
      selectedSchedule: clearSelectedSchedule
          ? null
          : (selectedSchedule ?? this.selectedSchedule),
      now: now ?? this.now,
      isLoading: isLoading ?? this.isLoading,
      isDetectingLocation: isDetectingLocation ?? this.isDetectingLocation,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PrayerNotifier extends StateNotifier<PrayerState> {
  final PrayerRepository _repository;
  final PrayerLocationService _locationService;
  final DateTime Function() _nowProvider;

  PrayerNotifier(
    this._repository, {
    PrayerLocationService? locationService,
    DateTime Function()? nowProvider,
    bool autoLoad = true,
  })  : _locationService = locationService ?? PrayerLocationService(),
        _nowProvider = nowProvider ?? DateTime.now,
        super(PrayerState.initial(now: (nowProvider ?? DateTime.now)())) {
    if (autoLoad) {
      Future.microtask(() => loadInitial());
    }
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<void> loadInitial() async {
    if (!mounted) return;
    final current = _nowProvider();
    final today = _dateOnly(current);

    state = state.copyWith(
      now: current,
      isLoading: state.todaySchedule == null,
      clearError: true,
    );

    try {
      final city = await _repository.getSelectedCity();
      if (!mounted) return;

      final tomorrow = today.add(const Duration(days: 1));
      final results = await Future.wait([
        _repository.getScheduleForDate(city.id, today),
        _repository.getScheduleForDate(city.id, tomorrow),
        _dateOnly(state.selectedDate) == today
            ? Future<DailyPrayerSchedule?>.value(null)
            : _repository.getScheduleForDate(city.id, state.selectedDate),
      ]);
      if (!mounted) return;

      final todaySched = results[0];
      final tomorrowSched = results[1];
      final selectedSched =
          _dateOnly(state.selectedDate) == today ? todaySched : results[2];

      state = state.copyWith(
        selectedCity: city,
        todaySchedule: todaySched,
        clearTodaySchedule: todaySched == null,
        tomorrowSchedule: tomorrowSched,
        clearTomorrowSchedule: tomorrowSched == null,
        selectedSchedule: selectedSched,
        clearSelectedSchedule: selectedSched == null,
        now: _nowProvider(),
        isLoading: false,
        errorMessage: selectedSched == null && todaySched == null
            ? 'Jadwal shalat belum tersedia. Periksa koneksi internet Anda.'
            : null,
        clearError: !(selectedSched == null && todaySched == null),
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat jadwal shalat: $e',
      );
    }
  }

  Future<void> refresh() => loadInitial();

  Future<void> selectCity(PrayerCity city) async {
    if (!mounted) return;
    state = state.copyWith(
      selectedCity: city,
      isLoading: true,
      clearError: true,
    );
    try {
      await _repository.saveSelectedCity(city);
      await loadInitial();
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal mengganti kota: $e',
      );
    }
  }

  Future<void> selectDate(DateTime date) async {
    if (!mounted) return;
    final target = _dateOnly(date);
    state = state.copyWith(
      selectedDate: target,
      isLoading: true,
      clearError: true,
    );
    try {
      final schedule =
          await _repository.getScheduleForDate(state.selectedCity.id, target);
      if (!mounted) return;
      state = state.copyWith(
        selectedSchedule: schedule,
        clearSelectedSchedule: schedule == null,
        isLoading: false,
        errorMessage: schedule == null
            ? 'Jadwal tanggal tersebut tidak ditemukan.'
            : null,
        clearError: schedule != null,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Gagal memuat jadwal: $e',
      );
    }
  }

  Future<void> goToPreviousDay() =>
      selectDate(state.selectedDate.subtract(const Duration(days: 1)));

  Future<void> goToNextDay() =>
      selectDate(state.selectedDate.add(const Duration(days: 1)));

  Future<void> goToToday() => selectDate(_dateOnly(_nowProvider()));

  void tickNow([DateTime? overrideNow]) {
    if (!mounted) return;
    final nextNow = overrideNow ?? _nowProvider();
    final prevDay = _dateOnly(state.now);
    final newDay = _dateOnly(nextNow);

    state = state.copyWith(now: nextNow);
    if (prevDay != newDay) {
      loadInitial();
    }
  }

  Future<List<PrayerCity>> searchCities(String query) {
    return _repository.getCities(query: query);
  }

  Future<PrayerLocationDetectionResult> detectAndSelectCityByGps() async {
    if (!mounted) {
      return const PrayerLocationDetectionResult.error(
        failure: PrayerLocationFailure.unknown,
        message: 'Halaman jadwal shalat tidak aktif.',
      );
    }

    if (state.isDetectingLocation) {
      return const PrayerLocationDetectionResult.error(
        failure: PrayerLocationFailure.unknown,
        message: 'Deteksi lokasi GPS sedang berlangsung.',
      );
    }

    state = state.copyWith(isDetectingLocation: true);
    try {
      final cities = await _repository.getCities();
      if (!mounted) {
        return const PrayerLocationDetectionResult.error(
          failure: PrayerLocationFailure.unknown,
          message: 'Halaman jadwal shalat ditutup sebelum deteksi selesai.',
        );
      }

      final result = await _locationService.detectPrayerCity(cities);
      if (!mounted) return result;

      state = state.copyWith(isDetectingLocation: false);
      if (result.isSuccess && result.city != null) {
        await selectCity(result.city!);
      }
      return result;
    } catch (_) {
      if (mounted) {
        state = state.copyWith(isDetectingLocation: false);
      }
      return const PrayerLocationDetectionResult.error(
        failure: PrayerLocationFailure.unknown,
        message: 'Gagal mendeteksi lokasi GPS. Coba lagi.',
      );
    }
  }

  Future<bool> openLocationSettings() => _locationService.openLocationSettings();

  Future<bool> openAppSettings() => _locationService.openAppSettings();
}

final prayerProvider =
    StateNotifierProvider<PrayerNotifier, PrayerState>((ref) {
  return PrayerNotifier(
    ref.watch(prayerRepositoryProvider),
    locationService: ref.watch(prayerLocationServiceProvider),
  );
});
