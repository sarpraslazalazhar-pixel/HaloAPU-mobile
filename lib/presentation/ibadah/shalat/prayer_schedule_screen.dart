import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:halo_apu_mobile/core/services/prayer_location_service.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/prayer_provider.dart';
import 'package:halo_apu_mobile/presentation/ibadah/shalat/widgets/city_picker_sheet.dart';
import 'package:halo_apu_mobile/presentation/widgets/shimmer.dart';

class PrayerScheduleScreen extends ConsumerStatefulWidget {
  const PrayerScheduleScreen({super.key});

  @override
  ConsumerState<PrayerScheduleScreen> createState() =>
      _PrayerScheduleScreenState();
}

class _PrayerScheduleScreenState extends ConsumerState<PrayerScheduleScreen>
    with WidgetsBindingObserver {
  Timer? _minuteTimer;
  bool _isPaused = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimer();
  }

  void _startTimer() {
    _minuteTimer?.cancel();
    if (_isPaused) return;
    _minuteTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) {
        if (!mounted || _isPaused) return;
        ref.read(prayerProvider.notifier).tickNow();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _isPaused = true;
      _minuteTimer?.cancel();
      _minuteTimer = null;
    } else if (state == AppLifecycleState.resumed) {
      _isPaused = false;
      if (mounted) {
        ref.read(prayerProvider.notifier).tickNow();
      }
      _startTimer();
    }
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _openCityPicker(PrayerCity currentCity) async {
    final picked =
        await CityPickerSheet.show(context, selectedCity: currentCity);
    if (picked != null && picked.id != currentCity.id && mounted) {
      ref.read(prayerProvider.notifier).selectCity(picked);
    }
  }

  Future<void> _detectLocationByGps() async {
    final notifier = ref.read(prayerProvider.notifier);
    final result = await notifier.detectAndSelectCityByGps();
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    if (result.isSuccess && result.city != null) {
      final cityName = result.city!.displayName;
      final areaHint = result.detectedArea;
      final text = (areaHint != null &&
              areaHint.isNotEmpty &&
              !areaHint.toLowerCase().contains(cityName.toLowerCase()))
          ? 'Lokasi jadwal shalat diperbarui ke $cityName ($areaHint)'
          : 'Lokasi jadwal shalat diperbarui ke $cityName (GPS)';
      messenger.showSnackBar(
        SnackBar(
          content: Text(text),
          backgroundColor: const Color(0xFF00768C),
        ),
      );
      return;
    }

    SnackBarAction? action;
    if (result.failure == PrayerLocationFailure.permissionDeniedForever) {
      action = SnackBarAction(
        label: 'Pengaturan',
        textColor: Colors.white,
        onPressed: () {
          notifier.openAppSettings();
        },
      );
    } else if (result.failure == PrayerLocationFailure.serviceDisabled) {
      action = SnackBarAction(
        label: 'Aktifkan GPS',
        textColor: Colors.white,
        onPressed: () {
          notifier.openLocationSettings();
        },
      );
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          result.message ?? 'Gagal mendeteksi lokasi GPS.',
        ),
        action: action,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(prayerProvider);
    final notifier = ref.read(prayerProvider.notifier);

    return Scaffold(
      backgroundColor: const Color(0xFFF7FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0,
        titleSpacing: 0,
        title: const Text(
          'Jadwal Shalat',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Deteksi Lokasi GPS',
            onPressed: state.isDetectingLocation ? null : _detectLocationByGps,
            icon: state.isDetectingLocation
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF00768C),
                    ),
                  )
                : const Icon(
                    Icons.my_location_rounded,
                    size: 20,
                    color: Color(0xFF00768C),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Material(
                color: const Color(0xFFEAF8FB),
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  key: const ValueKey('prayer_city_picker_button'),
                  onTap: () => _openCityPicker(state.selectedCity),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 132),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFCBEBF2)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 14,
                          color: Color(0xFF00768C),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            state.selectedCity.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF00768C),
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: Color(0xFF00768C),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: notifier.refresh,
        color: const Color(0xFF00768C),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            _HeroCountdownCard(
              selectedCity: state.selectedCity,
              selectedDate: state.selectedDate,
              nextPrayer: state.nextPrayer,
              isLoading: state.isLoading && state.todaySchedule == null,
              onCityTap: () => _openCityPicker(state.selectedCity),
            ),
            const SizedBox(height: 16),
            _DateNavigatorBar(
              selectedDate: state.selectedDate,
              isViewingToday: state.isViewingToday,
              onPrev: notifier.goToPreviousDay,
              onToday: notifier.goToToday,
              onNext: notifier.goToNextDay,
            ),
            const SizedBox(height: 14),
            if (state.isLoading && state.selectedSchedule == null)
              const _PrayerScheduleSkeleton()
            else if (state.errorMessage != null &&
                state.selectedSchedule == null)
              _PrayerErrorState(
                message: state.errorMessage!,
                onRetry: notifier.refresh,
              )
            else if (state.selectedSchedule == null)
              _PrayerEmptyState(onRetry: notifier.refresh)
            else
              _PrayerTimeListCard(
                schedule: state.selectedSchedule!,
                nextPrayer: state.isViewingToday ? state.nextPrayer : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _HeroCountdownCard extends StatelessWidget {
  final PrayerCity selectedCity;
  final DateTime selectedDate;
  final NextPrayerInfo? nextPrayer;
  final bool isLoading;
  final VoidCallback onCityTap;

  const _HeroCountdownCard({
    required this.selectedCity,
    required this.selectedDate,
    required this.nextPrayer,
    required this.isLoading,
    required this.onCityTap,
  });

  @override
  Widget build(BuildContext context) {
    final gregorianLabel = _formatIndonesianDate(selectedDate);
    final hijriLabel = _formatHijriDate(selectedDate);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF005F73), Color(0xFF0096B4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF005F73).withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      gregorianLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hijriLabel,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
                child: const Text(
                  'Standar Kemenag RI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'SHALAT BERIKUTNYA',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 6),
          if (isLoading)
            const Row(
              children: [
                ShimmerBox(width: 150, height: 30, radius: 8),
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nextPrayer != null
                            ? '${nextPrayer!.name} • ${nextPrayer!.time}'
                            : 'Menunggu Data Jadwal',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (nextPrayer != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                nextPrayer!.isTomorrow
                                    ? '${nextPrayer!.countdownLabel} (Besok)'
                                    : nextPrayer!.countdownLabel,
                                style: const TextStyle(
                                  color: Color(0xFF005F73),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          GestureDetector(
                            onTap: onCityTap,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.location_on_rounded,
                                  size: 14,
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    selectedCity.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.92),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      decoration: TextDecoration.underline,
                                      decorationColor:
                                          Colors.white.withValues(alpha: 0.5),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mosque_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _DateNavigatorBar extends StatelessWidget {
  final DateTime selectedDate;
  final bool isViewingToday;
  final VoidCallback onPrev;
  final VoidCallback onToday;
  final VoidCallback onNext;

  const _DateNavigatorBar({
    required this.selectedDate,
    required this.isViewingToday,
    required this.onPrev,
    required this.onToday,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: onPrev,
            tooltip: 'Hari Sebelumnya',
            icon: const Icon(Icons.chevron_left_rounded,
                color: Color(0xFF00768C)),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatIndonesianDate(selectedDate),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                if (!isViewingToday) ...[
                  const SizedBox(height: 2),
                  GestureDetector(
                    onTap: onToday,
                    child: const Text(
                      'Kembali ke Hari Ini',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF00768C),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onNext,
            tooltip: 'Hari Berikutnya',
            icon: const Icon(Icons.chevron_right_rounded,
                color: Color(0xFF00768C)),
          ),
        ],
      ),
    );
  }
}

class _PrayerTimeListCard extends StatelessWidget {
  final DailyPrayerSchedule schedule;
  final NextPrayerInfo? nextPrayer;

  const _PrayerTimeListCard({
    required this.schedule,
    required this.nextPrayer,
  });

  IconData _iconForPrayer(String name) {
    switch (name) {
      case 'Imsak':
        return Icons.nights_stay_outlined;
      case 'Subuh':
        return Icons.wb_twilight_rounded;
      case 'Terbit':
        return Icons.wb_sunny_outlined;
      case 'Dhuha':
        return Icons.light_mode_rounded;
      case 'Dzuhur':
        return Icons.wb_sunny_rounded;
      case 'Ashar':
        return Icons.brightness_6_rounded;
      case 'Maghrib':
        return Icons.nights_stay_rounded;
      case 'Isya':
        return Icons.dark_mode_rounded;
      default:
        return Icons.access_time_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = schedule.orderedEntries;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          for (int i = 0; i < entries.length; i++) ...[
            Builder(
              builder: (context) {
                final entry = entries[i];
                final isNext = nextPrayer != null &&
                    !nextPrayer!.isTomorrow &&
                    nextPrayer!.name == entry.name;
                return Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: isNext ? const Color(0xFFEAF8FB) : Colors.transparent,
                    borderRadius: BorderRadius.vertical(
                      top: i == 0 ? const Radius.circular(20) : Radius.zero,
                      bottom: i == entries.length - 1
                          ? const Radius.circular(20)
                          : Radius.zero,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: isNext
                              ? const Color(0xFF00768C)
                              : entry.isFardhu
                                  ? const Color(0xFFE0F4FE)
                                  : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _iconForPrayer(entry.name),
                          size: 18,
                          color: isNext
                              ? Colors.white
                              : entry.isFardhu
                                  ? const Color(0xFF00768C)
                                  : const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Row(
                          children: [
                            Text(
                              entry.name,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: isNext || entry.isFardhu
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isNext
                                    ? const Color(0xFF005F73)
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                            if (isNext) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00768C),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: const Text(
                                  'Berikutnya',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Text(
                        entry.time,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: isNext
                              ? FontWeight.w800
                              : FontWeight.w700,
                          color: isNext
                              ? const Color(0xFF005F73)
                              : const Color(0xFF1E293B),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            if (i < entries.length - 1)
              const Divider(
                height: 1,
                indent: 64,
                endIndent: 16,
                color: Color(0xFFF1F5F9),
              ),
          ],
        ],
      ),
    );
  }
}

class _PrayerScheduleSkeleton extends StatelessWidget {
  const _PrayerScheduleSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: List.generate(
          8,
          (index) => Padding(
            padding: EdgeInsets.only(bottom: index == 7 ? 0 : 14),
            child: const Row(
              children: [
                ShimmerBox(width: 36, height: 36, radius: 10),
                SizedBox(width: 12),
                ShimmerBox(width: 90, height: 16, radius: 4),
                Spacer(),
                ShimmerBox(width: 52, height: 18, radius: 4),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PrayerErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _PrayerErrorState({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_rounded,
              size: 44, color: Color(0xFF94A3B8)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13.5, color: Color(0xFF475569)),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Coba Lagi'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00768C),
              foregroundColor: Colors.white,
              minimumSize: const Size(160, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrayerEmptyState extends StatelessWidget {
  final VoidCallback onRetry;

  const _PrayerEmptyState({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return _PrayerErrorState(
      message: 'Jadwal shalat belum tersedia untuk tanggal ini.',
      onRetry: onRetry,
    );
  }
}

String _formatIndonesianDate(DateTime date) {
  const days = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  const months = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];
  final dayName = days[(date.weekday - 1).clamp(0, 6)];
  final monthName = months[(date.month - 1).clamp(0, 11)];
  return '$dayName, ${date.day} $monthName ${date.year}';
}

/// Konversi kalender Masehi ke Hijriyah tabular Kuwaiti (pure Dart, tanpa paket tambahan).
String _formatHijriDate(DateTime date) {
  const hijriMonths = [
    'Muharram',
    'Safar',
    'Rabiul Awal',
    'Rabiul Akhir',
    'Jumadil Awal',
    'Jumadil Akhir',
    'Rajab',
    'Syaban',
    'Ramadhan',
    'Syawal',
    'Dzulqaidah',
    'Dzulhijjah',
  ];

  final a = (14 - date.month) ~/ 12;
  final y = date.year + 4800 - a;
  final m = date.month + 12 * a - 3;
  final jd = date.day +
      ((153 * m + 2) ~/ 5) +
      365 * y +
      (y ~/ 4) -
      (y ~/ 100) +
      (y ~/ 400) -
      32045;

  var l = jd - 1948440 + 10632;
  final n = (l - 1) ~/ 10631;
  l = l - 10631 * n + 354;
  final j = ((10985 - l) ~/ 5316) * ((50 * l) ~/ 17719) +
      (l ~/ 5670) * ((43 * l) ~/ 15238);
  l = l -
      ((30 - j) ~/ 15) * ((17719 * j) ~/ 50) -
      (j ~/ 16) * ((15238 * j) ~/ 43) +
      29;
  final hMonth = (24 * l) ~/ 709;
  final hDay = l - ((709 * hMonth) ~/ 24);
  final hYear = 30 * n + j - 30;

  final monthName = hijriMonths[(hMonth - 1).clamp(0, 11)];
  return '$hDay $monthName $hYear H';
}
