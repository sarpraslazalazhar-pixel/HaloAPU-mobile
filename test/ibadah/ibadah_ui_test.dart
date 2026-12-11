import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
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

class _FakePrayerRepository extends PrayerRepository {
  final DailyPrayerSchedule schedule;
  final PrayerCity city;

  _FakePrayerRepository({
    required this.schedule,
  }) : city = PrayerCity.defaultJakarta;

  @override
  Future<PrayerCity> getSelectedCity() async => city;

  @override
  Future<DailyPrayerSchedule?> getScheduleForDate(
    String cityId,
    DateTime date,
  ) async =>
      schedule;

  @override
  Future<List<PrayerCity>> getCities({String query = ''}) async => [city];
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
            title: 'Dzikir Pertama',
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

        expect(
          find.text('Susunan Ustadz Yazid bin Abdul Qadir Jawas'),
          findsOneWidget,
        );
        expect(find.text('Dzikir Pertama'), findsOneWidget);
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
  });
}
