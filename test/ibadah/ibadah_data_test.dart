import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/data/repositories/dzikir_repository.dart';
import 'package:halo_apu_mobile/data/repositories/prayer_repository.dart';
import 'package:halo_apu_mobile/data/repositories/quran_repository.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/dzikir_item_model.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/prayer_schedule_model.dart';
import 'package:halo_apu_mobile/domain/models/ibadah/quran_models.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockHttpAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;

  _MockHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    DzikirRepository.clearMemoryCacheForTesting();
    tempDir = await Directory.systemTemp.createTemp('halo_apu_ibadah_test_');
    Hive.init(tempDir.path);
    await CacheService.init();
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Prayer models & PrayerRepository', () {
    const todaySchedule = DailyPrayerSchedule(
      dateKey: '2026-12-11',
      tanggalLabel: 'Jumat, 11/12/2026',
      imsak: '04:01',
      subuh: '04:11',
      terbit: '05:29',
      dhuha: '05:57',
      dzuhur: '11:54',
      ashar: '15:18',
      maghrib: '18:05',
      isya: '19:20',
    );

    const tomorrowSchedule = DailyPrayerSchedule(
      dateKey: '2026-12-12',
      tanggalLabel: 'Sabtu, 12/12/2026',
      imsak: '04:02',
      subuh: '04:12',
      terbit: '05:30',
      dhuha: '05:58',
      dzuhur: '11:55',
      ashar: '15:19',
      maghrib: '18:06',
      isya: '19:21',
    );

    test('PrayerCity.displayName formats uppercase Kemenag city to Title Case', () {
      expect(PrayerCity.defaultJakarta.displayName, 'Kota Jakarta');
      const bandung = PrayerCity(id: '1221', lokasi: 'KAB. BANDUNG BARAT');
      expect(bandung.displayName, 'Kab. Bandung Barat');
    });

    test('computeNextPrayer handles dawn, midday, evening, and <1m countdown', () {
      final dawn = todaySchedule.computeNextPrayer(
        DateTime(2026, 12, 11, 3, 15),
      );
      expect(dawn.name, 'Subuh');
      expect(dawn.time, '04:11');
      expect(dawn.isTomorrow, isFalse);
      expect(dawn.countdownLabel, '56m lagi');

      final midday = todaySchedule.computeNextPrayer(
        DateTime(2026, 12, 11, 9, 41),
      );
      expect(midday.name, 'Dzuhur');
      expect(midday.time, '11:54');
      expect(midday.isTomorrow, isFalse);
      expect(midday.countdownLabel, '2j 13m lagi');

      final evening = todaySchedule.computeNextPrayer(
        DateTime(2026, 12, 11, 18, 20),
      );
      expect(evening.name, 'Isya');
      expect(evening.time, '19:20');
      expect(evening.isTomorrow, isFalse);
      expect(evening.countdownLabel, '1j lagi');

      final almostSubuh = todaySchedule.computeNextPrayer(
        DateTime(2026, 12, 11, 4, 10, 30),
      );
      expect(almostSubuh.name, 'Subuh');
      expect(almostSubuh.countdownLabel, '< 1m lagi');
    });

    test('computeNextPrayer rolls over to tomorrow Subuh after Isya', () {
      final afterIsya = todaySchedule.computeNextPrayer(
        DateTime(2026, 12, 11, 21, 12),
        tomorrow: tomorrowSchedule,
      );
      expect(afterIsya.name, 'Subuh');
      expect(afterIsya.time, '04:12');
      expect(afterIsya.isTomorrow, isTrue);
      expect(afterIsya.remaining, const Duration(hours: 7));
      expect(afterIsya.countdownLabel, '7j lagi');
    });

    test('resolveDzikirPeriodForSchedule switches to pagi at Subuh and petang at Ashar', () {
      expect(
        resolveDzikirPeriodForSchedule(
          DateTime(2026, 12, 16, 4, 10),
          schedule: todaySchedule,
        ),
        DzikirPeriod.petang,
      );
      expect(
        resolveDzikirPeriodForSchedule(
          DateTime(2026, 12, 16, 4, 11),
          schedule: todaySchedule,
        ),
        DzikirPeriod.pagi,
      );
      expect(
        resolveDzikirPeriodForSchedule(
          DateTime(2026, 12, 16, 15, 10),
          schedule: todaySchedule,
        ),
        DzikirPeriod.pagi,
      );
      expect(
        resolveDzikirPeriodForSchedule(
          DateTime(2026, 12, 16, 15, 18),
          schedule: todaySchedule,
        ),
        DzikirPeriod.petang,
      );
      expect(
        resolveDzikirPeriodForSchedule(DateTime(2026, 12, 16, 15, 0)),
        DzikirPeriod.petang,
      );
      expect(
        resolveDzikirPeriodForSchedule(DateTime(2026, 12, 16, 5, 0)),
        DzikirPeriod.pagi,
      );
    });

    test('PrayerRepository auto-prunes cached monthly schedules to at most 2 months', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) {
        final segments = options.uri.pathSegments;
        final year = segments[segments.length - 2];
        final month = segments.last;
        final payload = {
          'status': true,
          'data': {
            'id': '1301',
            'lokasi': 'KOTA JAKARTA',
            'jadwal': [
              {
                'tanggal': '01/$month/$year',
                'imsak': '04:01',
                'subuh': '04:11',
                'terbit': '05:29',
                'dhuha': '05:57',
                'dzuhur': '11:54',
                'ashar': '15:18',
                'maghrib': '18:05',
                'isya': '19:20',
                'date': '$year-$month-01',
              },
            ],
          },
        };
        return ResponseBody.fromString(
          jsonEncode(payload),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final repo = PrayerRepository(dio: dio);
      await repo.getMonthlySchedule('1301', 2026, 10);
      await repo.getMonthlySchedule('1301', 2026, 11);
      await repo.getMonthlySchedule('1301', 2026, 12);

      expect(CacheService.get('prayer_schedule_1301_2026_10'), isNull);
      expect(CacheService.get('prayer_schedule_1301_2026_11'), isNotNull);
      expect(CacheService.get('prayer_schedule_1301_2026_12'), isNotNull);
    });
  });

  group('Dzikir models, dataset & DzikirRepository', () {
    test('loads all 22 complete items and filters pagi vs petang accurately', () async {
      final repo = DzikirRepository();
      final pagiItems = await repo.loadItems(DzikirPeriod.pagi);
      final petangItems = await repo.loadItems(DzikirPeriod.petang);

      final allIds = <int>{
        ...pagiItems.map((e) => e.id),
        ...petangItems.map((e) => e.id),
      };
      expect(allIds.length, 22);
      expect(pagiItems.length, 21); // Excludes #21 (petang only)
      expect(petangItems.length, 20); // Excludes #18 & #19 (pagi only)

      expect(pagiItems.any((e) => e.id == 18), isTrue);
      expect(pagiItems.any((e) => e.id == 19), isTrue);
      expect(pagiItems.any((e) => e.id == 21), isFalse);

      expect(petangItems.any((e) => e.id == 18), isFalse);
      expect(petangItems.any((e) => e.id == 19), isFalse);
      expect(petangItems.any((e) => e.id == 21), isTrue);

      for (final item in [...pagiItems, ...petangItems]) {
        expect(item.title.trim(), isNotEmpty);
        expect((item.shortTitle ?? '').trim(), isNotEmpty);
        expect(item.category.trim(), isNotEmpty);
        expect(item.arabicPagi.trim(), isNotEmpty);
        expect(item.latinPagi.trim(), isNotEmpty);
        expect(item.translationPagi.trim(), isNotEmpty);
        expect(item.reference.trim(), isNotEmpty);
        expect(item.virtue.trim(), isNotEmpty);
        expect(item.targetCount, greaterThan(0));
        expect(item.title.contains('/'), isFalse);
        expect(item.arabicPagi.contains('...'), isFalse);
        expect(item.latinPagi.contains('...'), isFalse);
        expect(item.translationPagi.contains('...'), isFalse);
      }

      // Period-specific titles, short labels & wording on #6, #7, #15
      final item6 = pagiItems.firstWhere((e) => e.id == 6);
      expect(item6.titleFor(DzikirPeriod.pagi), contains('Pagi'));
      expect(item6.titleFor(DzikirPeriod.pagi).contains('Petang'), isFalse);
      expect(item6.titleFor(DzikirPeriod.petang), contains('Petang'));
      expect(item6.titleFor(DzikirPeriod.petang).contains('Pagi'), isFalse);
      expect(item6.shortTitleFor(DzikirPeriod.pagi), 'Doa Masuk Pagi');
      expect(item6.shortTitleFor(DzikirPeriod.petang), 'Doa Masuk Petang');
      expect(item6.arabicFor(DzikirPeriod.pagi), contains('أَصْبَحْنَا'));
      expect(item6.arabicFor(DzikirPeriod.petang), contains('أَمْسَيْنَا'));
      expect(item6.latinFor(DzikirPeriod.pagi), contains('Ashbahnaa'));
      expect(item6.latinFor(DzikirPeriod.petang), contains('Amsainaa'));
      expect(item6.translationFor(DzikirPeriod.pagi), contains('waktu pagi'));
      expect(item6.translationFor(DzikirPeriod.petang), contains('waktu petang'));

      final item7 = pagiItems.firstWhere((e) => e.id == 7);
      expect(item7.shortTitleFor(DzikirPeriod.pagi), 'Doa Pertolongan Pagi');
      expect(item7.shortTitleFor(DzikirPeriod.petang), 'Doa Pertolongan Petang');
      expect(item7.latinFor(DzikirPeriod.pagi), contains('ilaikan-nusyuur'));
      expect(item7.latinFor(DzikirPeriod.petang), contains('ilaikal-mashiir'));

      final item15 = pagiItems.firstWhere((e) => e.id == 15);
      expect(item15.shortTitleFor(DzikirPeriod.pagi), 'Doa Fitrah Islam Pagi');
      expect(item15.shortTitleFor(DzikirPeriod.petang), 'Doa Fitrah Islam Petang');
      expect(item15.latinFor(DzikirPeriod.pagi), contains('Ashbahnaa'));
      expect(item15.latinFor(DzikirPeriod.petang), contains('Amsainaa'));

      final item17 = pagiItems.firstWhere((e) => e.id == 17);
      expect(item17.targetCount, 10);
      expect(
        item17.countNoteFor(DzikirPeriod.pagi),
        'Dibaca 10x di waktu pagi (atau 100x untuk keutamaan penuh dalam sehari)',
      );
      expect(
        item17.countNoteFor(DzikirPeriod.petang),
        'Dibaca 10x di waktu petang (keutamaan 100x khusus di waktu pagi)',
      );
    });

    test('DzikirItem.isMilestone detects target, 33 multiples, and 10 multiples for target >= 30', () {
      expect(DzikirItem.isMilestone(0, 100), isFalse);
      expect(DzikirItem.isMilestone(1, 1), isTrue);
      expect(DzikirItem.isMilestone(3, 3), isTrue);
      expect(DzikirItem.isMilestone(33, 100), isTrue);
      expect(DzikirItem.isMilestone(66, 100), isTrue);
      expect(DzikirItem.isMilestone(10, 100), isTrue);
      expect(DzikirItem.isMilestone(5, 10), isFalse);
      expect(DzikirItem.isMilestone(10, 10), isTrue);
      expect(DzikirItem.isMilestone(14, 100), isFalse);
    });

    test('daily dzikir counts persist within same date and auto-reset on new date', () async {
      final repo = DzikirRepository();
      final day1 = DateTime(2026, 12, 11, 7, 0);
      final day2 = DateTime(2026, 12, 12, 6, 30);

      await repo.saveDailyCounts(DzikirPeriod.pagi, {1: 1, 16: 45}, now: day1);
      await repo.saveDailyCounts(DzikirPeriod.petang, {21: 3}, now: day1);

      expect(
        await repo.loadDailyCounts(DzikirPeriod.pagi, now: day1),
        {1: 1, 16: 45},
      );
      expect(
        await repo.loadDailyCounts(DzikirPeriod.petang, now: day1),
        {21: 3},
      );

      // New day automatically resets both periods
      expect(await repo.loadDailyCounts(DzikirPeriod.pagi, now: day2), isEmpty);
      expect(await repo.loadDailyCounts(DzikirPeriod.petang, now: day2), isEmpty);
    });
  });

  group('Quran models & QuranRepository', () {
    test('SurahSummary.showHeaderBasmalah is false for 1 & 9, true for 2 & 18', () {
      const s1 = SurahSummary(
        nomor: 1,
        nama: 'الفاتحة',
        namaLatin: 'Al-Fatihah',
        jumlahAyat: 7,
        tempatTurun: 'Mekah',
        arti: 'Pembukaan',
      );
      const s2 = SurahSummary(
        nomor: 2,
        nama: 'البقرة',
        namaLatin: 'Al-Baqarah',
        jumlahAyat: 286,
        tempatTurun: 'Madinah',
        arti: 'Sapi',
      );
      const s9 = SurahSummary(
        nomor: 9,
        nama: 'التوبة',
        namaLatin: 'At-Taubah',
        jumlahAyat: 129,
        tempatTurun: 'Madinah',
        arti: 'Pengampunan',
      );
      const s18 = SurahSummary(
        nomor: 18,
        nama: 'الكهف',
        namaLatin: 'Al-Kahfi',
        jumlahAyat: 110,
        tempatTurun: 'Mekah',
        arti: 'Goa',
      );

      expect(s1.showHeaderBasmalah, isFalse);
      expect(s9.showHeaderBasmalah, isFalse);
      expect(s2.showHeaderBasmalah, isTrue);
      expect(s18.showHeaderBasmalah, isTrue);
    });

    test('QuranRepository caps cached surah details at 15 via LRU and preserves bookmarks', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) {
        final nomor = int.parse(options.uri.pathSegments.last);
        final payload = {
          'code': 200,
          'data': {
            'nomor': nomor,
            'nama': 'سورة $nomor',
            'namaLatin': 'Surah $nomor',
            'jumlahAyat': 7,
            'tempatTurun': 'Mekah',
            'arti': 'Arti $nomor',
            'deskripsi': 'Deskripsi $nomor',
            'ayat': [
              {
                'nomorAyat': 1,
                'teksArab': 'بِسْمِ اللَّهِ',
                'teksLatin': 'Bismillaah',
                'teksIndonesia': 'Dengan nama Allah',
              },
            ],
            'suratSelanjutnya': nomor < 114
                ? {'nomor': nomor + 1, 'namaLatin': 'Surah ${nomor + 1}'}
                : false,
            'suratSebelumnya': nomor > 1
                ? {'nomor': nomor - 1, 'namaLatin': 'Surah ${nomor - 1}'}
                : false,
          },
        };
        return ResponseBody.fromString(
          jsonEncode(payload),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final repo = QuranRepository(dio: dio);

      final bookmark = QuranBookmark(
        surahNomor: 18,
        surahNamaLatin: 'Al-Kahfi',
        ayahNomor: 10,
        teksArab: 'رَبَّنَا آتِنَا مِن لَّدُنكَ رَحْمَةً',
        teksIndonesia: 'Wahai Tuhan kami, berikanlah rahmat kepada kami dari sisi-Mu',
        createdAt: DateTime(2026, 12, 11, 8, 0),
      );
      await repo.toggleBookmark(bookmark);
      await repo.saveLastRead(
        QuranLastRead(
          surahNomor: 18,
          surahNamaLatin: 'Al-Kahfi',
          surahNamaArab: 'الكهف',
          ayahNomor: 10,
          updatedAt: DateTime(2026, 12, 11, 8, 0),
        ),
      );

      for (var i = 1; i <= 17; i++) {
        final detail = await repo.getSurahDetail(i);
        expect(detail.summary.nomor, i);
      }

      expect(await repo.getCachedSurahCount(), QuranRepository.maxCachedSurahs);
      expect(await repo.getApproximateCacheBytes(), greaterThan(0));
      expect(CacheService.get('quran_surah_detail_1'), isNull);
      expect(CacheService.get('quran_surah_detail_2'), isNull);
      expect(CacheService.get('quran_surah_detail_3'), isNotNull);
      expect(CacheService.get('quran_surah_detail_17'), isNotNull);

      // Touch surah 3 (now MRU), then fetch surah 18 -> surah 4 should be evicted, not 3
      await repo.getSurahDetail(3);
      await repo.getSurahDetail(18);
      expect(await repo.getCachedSurahCount(), 15);
      expect(CacheService.get('quran_surah_detail_3'), isNotNull);
      expect(CacheService.get('quran_surah_detail_4'), isNull);
      expect(CacheService.get('quran_surah_detail_18'), isNotNull);

      // Clear surah cache must preserve bookmarks & last read
      await repo.clearSurahCache();
      expect(await repo.getCachedSurahCount(), 0);
      final bookmarks = await repo.getBookmarks();
      expect(bookmarks.length, 1);
      expect(bookmarks.first.key, '18_10');
      final lastRead = await repo.getLastRead();
      expect(lastRead?.surahNomor, 18);
      expect(lastRead?.ayahNomor, 10);

      // Toggle removes existing bookmark
      final afterToggle = await repo.toggleBookmark(bookmark);
      expect(afterToggle, isEmpty);

      // Display settings persist & clamp Arabic font size
      await repo.saveDisplaySettings(
        arabicFontSize: 30.0,
        showLatin: false,
        showTranslation: true,
        showTajwid: false,
      );
      final loadedDisplay = await repo.getDisplaySettings();
      expect(loadedDisplay.arabicFontSize, 30.0);
      expect(loadedDisplay.showLatin, isFalse);
      expect(loadedDisplay.showTranslation, isTrue);
      expect(loadedDisplay.showTajwid, isFalse);
    });
  });
}
