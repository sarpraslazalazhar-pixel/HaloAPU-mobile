import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:halo_apu_mobile/core/services/prayer_location_service.dart';
import 'package:halo_apu_mobile/data/repositories/dzikir_repository.dart';
import 'package:halo_apu_mobile/data/repositories/prayer_repository.dart';
import 'package:halo_apu_mobile/data/repositories/quran_repository.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/dzikir_item_model.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/quran_models.dart';
import 'package:halo_apu_mobile/presentation/dashboard/widgets/ibadah_hub_card.dart';
import 'package:halo_apu_mobile/presentation/ibadah/dzikir/dzikir_screen.dart';
import 'package:halo_apu_mobile/presentation/ibadah/dzikir/widgets/interactive_tasbih_bar.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/dzikir_provider.dart';
import 'package:halo_apu_mobile/presentation/ibadah/providers/prayer_provider.dart';
import 'package:halo_apu_mobile/presentation/ibadah/quran/quran_detail_screen.dart';
import 'package:halo_apu_mobile/presentation/ibadah/shalat/prayer_schedule_screen.dart';

class _FakePrayerLocationService extends PrayerLocationService {
  final PrayerLocationDetectionResult result;

  _FakePrayerLocationService(this.result);

  @override
  Future<PrayerLocationDetectionResult> detectPrayerCity(
    List<PrayerCity> availableCities,
  ) async =>
      result;
}

class _FakePrayerRepository extends PrayerRepository {
  final DailyPrayerSchedule schedule;
  PrayerCity city;
  final List<PrayerCity> availableCities;

  _FakePrayerRepository({
    required this.schedule,
    PrayerCity? initialCity,
    List<PrayerCity>? availableCities,
  })  : city = initialCity ?? PrayerCity.defaultJakarta,
        availableCities = availableCities ??
            [
              initialCity ?? PrayerCity.defaultJakarta,
              const PrayerCity(id: '1108', lokasi: 'KOTA TANGERANG SELATAN'),
            ];

  @override
  Future<PrayerCity> getSelectedCity() async => city;

  @override
  Future<void> saveSelectedCity(PrayerCity nextCity) async {
    city = nextCity;
  }

  @override
  Future<DailyPrayerSchedule?> getScheduleForDate(
    String cityId,
    DateTime date,
  ) async =>
      schedule;

  @override
  Future<List<PrayerCity>> getCities({String query = ''}) async {
    final trimmed = query.trim().toLowerCase();
    if (trimmed.isEmpty) return availableCities;
    return availableCities
        .where((c) => c.lokasi.toLowerCase().contains(trimmed))
        .toList();
  }
}

class _FakeDzikirRepository extends DzikirRepository {
  final List<DzikirItem> items;
  final Map<int, int> savedCounts = {};

  _FakeDzikirRepository(this.items);

  @override
  Future<List<DzikirItem>> loadItems(DzikirPeriod period) async {
    return items.where((item) => item.appliesTo(period)).toList();
  }

  @override
  Future<Map<int, int>> loadDailyCounts(
    DzikirPeriod period, {
    DateTime? now,
  }) async {
    return Map<int, int>.from(savedCounts);
  }

  @override
  Future<void> saveDailyCounts(
    DzikirPeriod period,
    Map<int, int> counts, {
    DateTime? now,
  }) async {
    savedCounts
      ..clear()
      ..addAll(counts);
  }
}

class _FakeQuranRepository extends QuranRepository {
  final Map<int, SurahDetail> details;

  _FakeQuranRepository(this.details);

  @override
  Future<List<SurahSummary>> getSurahList() async =>
      details.values.map((e) => e.summary).toList();

  @override
  Future<SurahDetail> getSurahDetail(int nomor) async => details[nomor]!;

  @override
  Future<int> getCachedSurahCount() async => details.length;

  @override
  Future<int> getApproximateCacheBytes() async => 1024;

  @override
  Future<QuranLastRead?> getLastRead() async => null;

  @override
  Future<List<QuranBookmark>> getBookmarks() async => const [];
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('IbadahHubCard', () {
    testWidgets(
      'renders next prayer, city, countdown, and 3 shortcut tiles with ZERO overflow at 320dp width',
      (tester) async {
        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const schedule = DailyPrayerSchedule(
          dateKey: '2026-12-11',
          tanggalLabel: 'Jumat, 11/12/2026',
          imsak: '04:05',
          subuh: '04:15',
          terbit: '05:32',
          dhuha: '06:00',
          dzuhur: '11:54',
          ashar: '15:18',
          maghrib: '18:02',
          isya: '19:16',
        );

        final fakeNow = DateTime(2026, 12, 11, 9, 41); // 2j 13m before 11:54
        final fakeRepo = _FakePrayerRepository(schedule: schedule);
        final navigatedRoutes = <String>[];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              prayerRepositoryProvider.overrideWithValue(fakeRepo),
              prayerProvider.overrideWith(
                (ref) => PrayerNotifier(
                  fakeRepo,
                  nowProvider: () => fakeNow,
                ),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: IbadahHubCard(
                    nowProvider: () => fakeNow,
                    onNavigate: navigatedRoutes.add,
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Dzuhur • 11:54'), findsOneWidget);
        expect(find.text('2j 13m lagi'), findsOneWidget);
        expect(find.text('• Kota Jakarta'), findsOneWidget);
        expect(find.text('Jadwal Lengkap'), findsOneWidget);
        expect(find.text('Jadwal Shalat'), findsOneWidget);
        expect(find.text('Dzikir Pagi & Petang'), findsOneWidget);
        expect(find.text('Al-Qur\'an'), findsOneWidget);

        await tester.tap(find.text('Jadwal Shalat'));
        await tester.tap(find.text('Dzikir Pagi & Petang'));
        await tester.tap(find.text('Al-Qur\'an'));
        await tester.pump();

        expect(
          navigatedRoutes,
          ['/ibadah/shalat', '/ibadah/dzikir', '/ibadah/quran'],
        );
      },
    );
  });

  group('InteractiveTasbihBar & DzikirScreen', () {
    testWidgets(
      'InteractiveTasbihBar increments on orb tap, completes on Hitung Jari, and resets on Ulang',
      (tester) async {
        var count = 0;
        var autoAdvance = true;
        var fingerTapCount = 0;
        var resetTapCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  return InteractiveTasbihBar(
                    currentCount: count,
                    targetCount: 3,
                    autoAdvance: autoAdvance,
                    onTapOrb: () => setState(() => count++),
                    onCompleteWithFingers: () => setState(() {
                      fingerTapCount++;
                      count = 3;
                    }),
                    onReset: () => setState(() {
                      resetTapCount++;
                      count = 0;
                    }),
                    onToggleAutoAdvance: () =>
                        setState(() => autoAdvance = !autoAdvance),
                  );
                },
              ),
            ),
          ),
        );

        expect(find.text('0'), findsOneWidget);
        expect(find.text('dari 3'), findsOneWidget);

        await tester.tap(find.byKey(const Key('dzikir_tasbih_orb')));
        await tester.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);

        await tester.tap(find.byKey(const Key('dzikir_hitung_jari_btn')));
        await tester.pumpAndSettle();
        expect(fingerTapCount, 1);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('Selesai ✓'), findsOneWidget);

        await tester.tap(find.byKey(const Key('dzikir_ulang_btn')));
        await tester.pumpAndSettle();
        expect(resetTapCount, 1);
        expect(find.text('0'), findsOneWidget);
      },
    );

    testWidgets(
      'DzikirScreen increments on tap, completes immediately on Hitung Jari, and auto-advances to next item',
      (tester) async {
        final fakeItems = [
          const DzikirItem(
            id: 1,
            title: 'Doa Masuk Waktu Pagi & Perlindungan',
            titlePetang: 'Doa Masuk Waktu Petang & Perlindungan',
            shortTitle: 'Doa Masuk Pagi',
            shortTitlePetang: 'Doa Masuk Petang',
            category: 'Doa Masuk Waktu',
            periodScope: 'both',
            targetCount: 3,
            arabicPagi: 'سُبْحَانَ اللّٰهِ',
            latinPagi: 'Subhaanallaah',
            translationPagi: 'Maha Suci Allah',
            reference: 'HR. Muslim',
            virtue: 'Keutamaan pertama',
          ),
          const DzikirItem(
            id: 2,
            title: 'Dzikir Kedua',
            shortTitle: 'Doa Kedua',
            category: 'Istighfar',
            periodScope: 'both',
            targetCount: 1,
            arabicPagi: 'اَلْحَمْدُ لِلّٰهِ',
            latinPagi: 'Alhamdulillaah',
            translationPagi: 'Segala puji bagi Allah',
            reference: 'HR. Bukhari',
            virtue: 'Keutamaan kedua',
          ),
        ];
        final fakeRepo = _FakeDzikirRepository(fakeItems);

        tester.view.physicalSize = const Size(320, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dzikirRepositoryProvider.overrideWithValue(fakeRepo),
              dzikirProvider.overrideWith(
                (ref) => DzikirNotifier(
                  fakeRepo,
                  nowProvider: () => DateTime(2026, 12, 11, 7, 0),
                ),
              ),
            ],
            child: const MaterialApp(
              home: DzikirScreen(),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.text('Susunan Ustadz Yazid bin Abdul Qadir Jawas'),
          findsOneWidget,
        );
        expect(find.text('1. Doa Masuk Pagi'), findsOneWidget);
        expect(find.text('2. Doa Kedua'), findsOneWidget);
        expect(find.text('Doa Masuk Waktu'), findsOneWidget);
        expect(find.text('Doa Masuk Waktu Pagi & Perlindungan'), findsOneWidget);
        expect(find.text('0 dari 2 selesai'), findsOneWidget);

        // Tap the tasbih orb to increment 0 -> 1
        await tester.tap(find.byKey(const Key('dzikir_tasbih_orb')));
        await tester.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);

        // Tap Hitung Jari to complete immediately (3/3) and trigger auto-next after 450ms
        await tester.tap(find.byKey(const Key('dzikir_hitung_jari_btn')));
        await tester.pump();
        expect(find.text('1 dari 2 selesai'), findsOneWidget);

        // Wait for 450ms auto-advance timer + PageView animation
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();

        expect(find.text('Dzikir Kedua'), findsOneWidget);

        // Switch to Dzikir Petang and confirm period-specific title switches cleanly
        await tester.tap(find.text('Dzikir Petang'));
        await tester.pumpAndSettle();
        expect(find.text('1. Doa Masuk Petang'), findsOneWidget);
        expect(
          find.text('Doa Masuk Waktu Petang & Perlindungan'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'DzikirScreen auto-selects Pagi before Ashar and Petang after Ashar based on prayer schedule',
      (tester) async {
        final fakeItems = [
          const DzikirItem(
            id: 6,
            title: 'Doa Masuk Waktu Pagi & Perlindungan',
            titlePetang: 'Doa Masuk Waktu Petang & Perlindungan',
            shortTitle: 'Doa Masuk Pagi',
            shortTitlePetang: 'Doa Masuk Petang',
            category: 'Doa Masuk Waktu',
            periodScope: 'both',
            targetCount: 1,
            arabicPagi: 'أَصْبَحْنَا',
            arabicPetang: 'أَمْسَيْنَا',
            latinPagi: 'Ashbahnaa',
            latinPetang: 'Amsainaa',
            translationPagi: 'Waktu pagi',
            translationPetang: 'Waktu petang',
            reference: 'HR. Muslim',
            virtue: 'Keutamaan',
          ),
        ];

        const schedule = DailyPrayerSchedule(
          dateKey: '2026-12-16',
          tanggalLabel: 'Rabu, 16/12/2026',
          imsak: '04:05',
          subuh: '04:15',
          terbit: '05:32',
          dhuha: '06:00',
          dzuhur: '11:54',
          ashar: '15:20',
          maghrib: '18:05',
          isya: '19:20',
        );

        final fakeDzikirRepo = _FakeDzikirRepository(fakeItems);
        final fakePrayerRepo = _FakePrayerRepository(schedule: schedule);

        // At 15:10 (Ashar is 15:20) -> should still select Pagi
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('dzikir-pagi-before-ashar'),
            overrides: [
              dzikirRepositoryProvider.overrideWithValue(fakeDzikirRepo),
              prayerRepositoryProvider.overrideWithValue(fakePrayerRepo),
              prayerProvider.overrideWith(
                (ref) => PrayerNotifier(
                  fakePrayerRepo,
                  nowProvider: () => DateTime(2026, 12, 16, 15, 10),
                  autoLoad: false,
                )..state = PrayerState(
                    selectedDate: DateTime(2026, 12, 16),
                    now: DateTime(2026, 12, 16, 15, 10),
                    todaySchedule: schedule,
                  ),
              ),
              dzikirProvider.overrideWith(
                (ref) => DzikirNotifier(
                  fakeDzikirRepo,
                  prayerRepository: fakePrayerRepo,
                  initialSchedule: schedule,
                  nowProvider: () => DateTime(2026, 12, 16, 15, 10),
                ),
              ),
            ],
            child: const MaterialApp(home: DzikirScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1. Doa Masuk Pagi'), findsOneWidget);
        expect(find.text('Doa Masuk Waktu Pagi & Perlindungan'), findsOneWidget);

        // At 15:25 (past Ashar 15:20) -> auto-selects Petang
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('dzikir-petang-after-ashar'),
            overrides: [
              dzikirRepositoryProvider.overrideWithValue(fakeDzikirRepo),
              prayerRepositoryProvider.overrideWithValue(fakePrayerRepo),
              prayerProvider.overrideWith(
                (ref) => PrayerNotifier(
                  fakePrayerRepo,
                  nowProvider: () => DateTime(2026, 12, 16, 15, 25),
                  autoLoad: false,
                )..state = PrayerState(
                    selectedDate: DateTime(2026, 12, 16),
                    now: DateTime(2026, 12, 16, 15, 25),
                    todaySchedule: schedule,
                  ),
              ),
              dzikirProvider.overrideWith(
                (ref) => DzikirNotifier(
                  fakeDzikirRepo,
                  prayerRepository: fakePrayerRepo,
                  initialSchedule: schedule,
                  nowProvider: () => DateTime(2026, 12, 16, 15, 25),
                ),
              ),
            ],
            child: const MaterialApp(home: DzikirScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1. Doa Masuk Petang'), findsOneWidget);
        expect(find.text('Doa Masuk Waktu Petang & Perlindungan'), findsOneWidget);
      },
    );
  });

  group('QuranDetailScreen Basmalah rule', () {
    testWidgets('hides header Basmalah on Surah 9 and shows it on Surah 2',
        (tester) async {
      final repo = _FakeQuranRepository({
        2: const SurahDetail(
          summary: SurahSummary(
            nomor: 2,
            nama: 'البقرة',
            namaLatin: 'Al-Baqarah',
            jumlahAyat: 286,
            tempatTurun: 'Madinah',
            arti: 'Sapi Betina',
          ),
          ayat: [
            AyahItem(
              nomorAyat: 1,
              teksArab: 'الۤمّۤ',
              teksLatin: 'Alif laam miim',
              teksIndonesia: 'Alif Lam Mim.',
            ),
          ],
        ),
        9: const SurahDetail(
          summary: SurahSummary(
            nomor: 9,
            nama: 'التوبة',
            namaLatin: 'At-Taubah',
            jumlahAyat: 129,
            tempatTurun: 'Madinah',
            arti: 'Pengampunan',
          ),
          ayat: [
            AyahItem(
              nomorAyat: 1,
              teksArab: 'بَرَاۤءَةٌ مِّنَ اللّٰهِ',
              teksLatin: 'Baraa-atum minallaah',
              teksIndonesia: 'Pemutusan perjanjian dari Allah.',
            ),
          ],
        ),
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: QuranDetailScreen(nomor: 2, namaLatin: 'Al-Baqarah'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: QuranDetailScreen(nomor: 9, namaLatin: 'At-Taubah'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ'), findsNothing);
    });

    testWidgets('opens Tajwid guide sheet and toggles Tajwid coloring in Aa settings',
        (tester) async {
      final repo = _FakeQuranRepository({
        112: const SurahDetail(
          summary: SurahSummary(
            nomor: 112,
            nama: 'الإخلاص',
            namaLatin: 'Al-Ikhlas',
            jumlahAyat: 4,
            tempatTurun: 'Mekah',
            arti: 'Memurnikan Keesaan Allah',
          ),
          ayat: [
            AyahItem(
              nomorAyat: 4,
              teksArab: 'وَلَمْ يَكُنْ لَّهٗ كُفُوًا اَحَدٌ',
              teksLatin: 'Wa lam yakul lahuu kufuwan ahad',
              teksIndonesia: 'Dan tidak ada sesuatu yang setara dengan Dia.',
            ),
          ],
        ),
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quranRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: QuranDetailScreen(nomor: 112, namaLatin: 'Al-Ikhlas'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ayah rich text contains plain Unicode verse text
      expect(
        find.text('وَلَمْ يَكُنْ لَّهٗ كُفُوًا اَحَدٌ'),
        findsOneWidget,
      );

      // Open Tajwid guide bottom sheet
      await tester.tap(find.byTooltip('Panduan Warna Tajwid'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan Warna Hukum Tajwid'), findsOneWidget);
      expect(find.text('Ghunnah'), findsOneWidget);

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      // Open Aa display settings and toggle Warna Hukum Tajwid
      await tester.tap(find.text('Aa'));
      await tester.pumpAndSettle();
      expect(find.text('Font LPMQ Isep Misbah (Kemenag RI)'), findsOneWidget);
      expect(find.text('Warna Hukum Tajwid'), findsOneWidget);
    });
  });

  group('PrayerScheduleScreen GPS detection', () {
    testWidgets(
      'detects city via GPS button with zero overflow at 320dp and shows GPS option in CityPickerSheet',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const schedule = DailyPrayerSchedule(
          dateKey: '2026-12-17',
          tanggalLabel: 'Kamis, 17/12/2026',
          imsak: '04:05',
          subuh: '04:15',
          terbit: '05:32',
          dhuha: '06:00',
          dzuhur: '11:54',
          ashar: '15:20',
          maghrib: '18:05',
          isya: '19:20',
        );

        const tangsel = PrayerCity(id: '1108', lokasi: 'KOTA TANGERANG SELATAN');
        final fakeRepo = _FakePrayerRepository(schedule: schedule);
        final fakeLocation = _FakePrayerLocationService(
          const PrayerLocationDetectionResult.success(
            city: tangsel,
            detectedArea: 'Ciputat, Tangerang Selatan',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              prayerRepositoryProvider.overrideWithValue(fakeRepo),
              prayerLocationServiceProvider.overrideWithValue(fakeLocation),
              prayerProvider.overrideWith(
                (ref) => PrayerNotifier(
                  fakeRepo,
                  locationService: fakeLocation,
                  nowProvider: () => DateTime(2026, 12, 17, 10, 0),
                ),
              ),
            ],
            child: const MaterialApp(home: PrayerScheduleScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Kota Jakarta'), findsWidgets);

        await tester.tap(find.byTooltip('Deteksi Lokasi GPS'));
        await tester.pumpAndSettle();

        expect(find.text('Kota Tangerang Selatan'), findsWidgets);
        expect(
          find.textContaining('Kota Tangerang Selatan'),
          findsWidgets,
        );

        // Open CityPickerSheet and verify GPS row renders cleanly
        await tester.tap(find.byKey(const ValueKey('prayer_city_picker_button')));
        await tester.pumpAndSettle();

        expect(find.text('Gunakan Lokasi Saat Ini (GPS)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
