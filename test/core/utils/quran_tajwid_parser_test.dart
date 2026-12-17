import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/utils/quran_tajwid_parser.dart';

void main() {
  group('QuranTajwidParser', () {
    test('preserves exact Unicode text integrity for Kemenag Arabic text', () {
      const samples = [
        'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
        'الۤمّۤ ۚ',
        'تَرْمِيْهِمْ بِحِجَارَةٍ مِّنْ سِجِّيْلٍۙ',
        'لَيُنْۢبَذَنَّ فِى الْحُطَمَةِۖ',
        'وَمَآ اُمِرُوْٓا اِلَّا لِيَعْبُدُوا اللّٰهَ',
        'الدُّنْيَا وَالْاٰخِرَةِ',
      ];

      for (final sample in samples) {
        final segments = tokenizeTajwid(sample);
        final rebuilt = segments.map((s) => s.text).join();
        expect(rebuilt, sample);
      }
    });

    test('detects Qalqalah Sugra & Kubra, Idgham Bilaghunnah, and excludes Mad Iwadh', () {
      final ikhlas3 = tokenizeTajwid('لَمْ يَلِدْ ۙ وَلَمْ يُوْلَدْۙ');
      expect(
        ikhlas3.where((s) => s.rule != null).map((s) => '${s.rule!.name}:${s.text}').toList(),
        ['qalqalah:دْ', 'qalqalah:دْ'],
      );

      final ikhlas4 = tokenizeTajwid('وَلَمْ يَكُنْ لَّهٗ كُفُوًا اَحَدٌ ࣖ');
      expect(
        ikhlas4.where((s) => s.rule != null).map((s) => '${s.rule!.name}:${s.text}').toList(),
        [
          'idghamBilaghunnah:نْ',
          'idghamBilaghunnah:لَّ',
          'qalqalah:دٌ',
        ],
      );

      final madIwadh = tokenizeTajwid('عَمَلًا رَشَدًا');
      expect(
        madIwadh.where((s) => s.rule == TajwidRuleId.qalqalah).toList(),
        isEmpty,
      );
    });

    test('detects Mim Sukun, Idgham Bighunnah, Ikhfa Haqiqi, Iqlab, Ghunnah, and Mad Panjang', () {
      final alFil4 = tokenizeTajwid('تَرْمِيْهِمْ بِحِجَارَةٍ مِّنْ سِجِّيْلٍۙ');
      expect(
        alFil4.where((s) => s.rule != null).map((s) => '${s.rule!.name}:${s.text}').toList(),
        [
          'mimSukun:مْ',
          'idghamBighunnah:ةٍ',
          'idghamBighunnah:مِّ',
          'ikhfa:نْ',
        ],
      );

      final alHumazah4 = tokenizeTajwid('كَلَّا لَيُنْۢبَذَنَّ فِى الْحُطَمَةِۖ');
      expect(
        alHumazah4.where((s) => s.rule != null).map((s) => '${s.rule!.name}:${s.text}').toList(),
        ['iqlab:نْۢ', 'ghunnah:نَّ'],
      );

      final idghamMimi = tokenizeTajwid('عَلَيْهِمْ مُّؤْصَدَةٌ');
      expect(
        idghamMimi.where((s) => s.rule != null).map((s) => '${s.rule!.name}:${s.text}').toList(),
        ['mimSukun:مْ', 'mimSukun:مُّ'],
      );

      final madSamples = tokenizeTajwid('وَمَآ اُمِرُوْٓا الۤمّۤ');
      expect(
        madSamples
            .where((s) => s.rule == TajwidRuleId.madPanjang)
            .map((s) => s.text)
            .toList(),
        ['آ', 'وْٓ', 'لۤمّۤ'],
      );
    });

    test('respects Izhar Wajib single-word exception and strong waqaf stop boundaries', () {
      final izharWajib = tokenizeTajwid('الدُّنْيَا بُنْيَانٌ صِنْوَانٌ قِنْوَانٌ');
      expect(
        izharWajib.where((s) => s.rule == TajwidRuleId.idghamBighunnah).toList(),
        isEmpty,
      );

      final waqafStop = tokenizeTajwid('نَارًا ۚ فَلَمَّآ');
      expect(
        waqafStop.where((s) => s.rule != null).map((s) => '${s.rule!.name}:${s.text}').toList(),
        ['ghunnah:مَّ', 'madPanjang:آ'],
      );
    });

    test('quranArabicTextStyle configures LPMQIsepMisbah font and buildTajwidTextSpan toggles color', () {
      final style = quranArabicTextStyle(fontSize: 28);
      expect(style.fontFamily, 'LPMQIsepMisbah');

      const sample = 'إِنَّ اللّٰهَ';
      final coloredSpan = buildTajwidTextSpan(
        arabicText: sample,
        baseStyle: style,
        showTajwid: true,
      );
      expect(coloredSpan.toPlainText(), sample);
      expect(coloredSpan.children, isNotEmpty);

      final plainSpan = buildTajwidTextSpan(
        arabicText: sample,
        baseStyle: style,
        showTajwid: false,
      );
      expect(plainSpan.toPlainText(), sample);
      expect(plainSpan.children, isNull);
    });
  });
}
