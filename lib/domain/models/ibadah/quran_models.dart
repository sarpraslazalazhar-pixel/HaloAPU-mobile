class SurahSummary {
  final int nomor;
  final String nama;
  final String namaLatin;
  final int jumlahAyat;
  final String tempatTurun;
  final String arti;
  final String deskripsi;

  const SurahSummary({
    required this.nomor,
    required this.nama,
    required this.namaLatin,
    required this.jumlahAyat,
    required this.tempatTurun,
    required this.arti,
    this.deskripsi = '',
  });

  factory SurahSummary.fromJson(Map<String, dynamic> json) {
    return SurahSummary(
      nomor: _toInt(json['nomor']),
      nama: json['nama']?.toString() ?? '',
      namaLatin: json['namaLatin']?.toString() ?? '',
      jumlahAyat: _toInt(json['jumlahAyat']),
      tempatTurun: json['tempatTurun']?.toString() ?? '',
      arti: json['arti']?.toString() ?? '',
      deskripsi: json['deskripsi']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'nomor': nomor,
        'nama': nama,
        'namaLatin': namaLatin,
        'jumlahAyat': jumlahAyat,
        'tempatTurun': tempatTurun,
        'arti': arti,
        'deskripsi': deskripsi,
      };

  bool get showHeaderBasmalah => nomor != 1 && nomor != 9;

  static int _toInt(dynamic val) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? 0;
    return 0;
  }
}

class AyahItem {
  final int nomorAyat;
  final String teksArab;
  final String teksLatin;
  final String teksIndonesia;

  const AyahItem({
    required this.nomorAyat,
    required this.teksArab,
    required this.teksLatin,
    required this.teksIndonesia,
  });

  factory AyahItem.fromJson(Map<String, dynamic> json) {
    return AyahItem(
      nomorAyat: SurahSummary._toInt(json['nomorAyat']),
      teksArab: json['teksArab']?.toString() ?? '',
      teksLatin: json['teksLatin']?.toString() ?? '',
      teksIndonesia: json['teksIndonesia']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'nomorAyat': nomorAyat,
        'teksArab': teksArab,
        'teksLatin': teksLatin,
        'teksIndonesia': teksIndonesia,
      };
}

class SurahDetail {
  final SurahSummary summary;
  final List<AyahItem> ayat;
  final int? nextSurahNomor;
  final String? nextSurahNamaLatin;
  final int? prevSurahNomor;
  final String? prevSurahNamaLatin;

  const SurahDetail({
    required this.summary,
    required this.ayat,
    this.nextSurahNomor,
    this.nextSurahNamaLatin,
    this.prevSurahNomor,
    this.prevSurahNamaLatin,
  });

  factory SurahDetail.fromJson(Map<String, dynamic> json) {
    final summaryMap = json['summary'] is Map
        ? Map<String, dynamic>.from(json['summary'] as Map)
        : json;
    final summary = SurahSummary.fromJson(summaryMap);

    final rawAyat = json['ayat'];
    final ayatList = <AyahItem>[];
    if (rawAyat is List) {
      for (final item in rawAyat) {
        if (item is Map) {
          ayatList.add(AyahItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    int? nextNomor;
    String? nextNamaLatin;
    final rawNext = json['suratSelanjutnya'];
    if (rawNext is Map) {
      nextNomor = SurahSummary._toInt(rawNext['nomor']);
      if (nextNomor == 0) nextNomor = null;
      nextNamaLatin = rawNext['namaLatin']?.toString();
    } else if (json['nextSurahNomor'] != null) {
      nextNomor = SurahSummary._toInt(json['nextSurahNomor']);
      if (nextNomor == 0) nextNomor = null;
      nextNamaLatin = json['nextSurahNamaLatin']?.toString();
    }

    int? prevNomor;
    String? prevNamaLatin;
    final rawPrev = json['suratSebelumnya'];
    if (rawPrev is Map) {
      prevNomor = SurahSummary._toInt(rawPrev['nomor']);
      if (prevNomor == 0) prevNomor = null;
      prevNamaLatin = rawPrev['namaLatin']?.toString();
    } else if (json['prevSurahNomor'] != null) {
      prevNomor = SurahSummary._toInt(json['prevSurahNomor']);
      if (prevNomor == 0) prevNomor = null;
      prevNamaLatin = json['prevSurahNamaLatin']?.toString();
    }

    return SurahDetail(
      summary: summary,
      ayat: ayatList,
      nextSurahNomor: nextNomor,
      nextSurahNamaLatin: nextNamaLatin,
      prevSurahNomor: prevNomor,
      prevSurahNamaLatin: prevNamaLatin,
    );
  }

  Map<String, dynamic> toJson() => {
        'summary': summary.toJson(),
        'ayat': ayat.map((a) => a.toJson()).toList(),
        'nextSurahNomor': nextSurahNomor,
        'nextSurahNamaLatin': nextSurahNamaLatin,
        'prevSurahNomor': prevSurahNomor,
        'prevSurahNamaLatin': prevSurahNamaLatin,
      };
}

class QuranLastRead {
  final int surahNomor;
  final String surahNamaLatin;
  final String surahNamaArab;
  final int ayahNomor;
  final DateTime updatedAt;

  const QuranLastRead({
    required this.surahNomor,
    required this.surahNamaLatin,
    required this.surahNamaArab,
    required this.ayahNomor,
    required this.updatedAt,
  });

  factory QuranLastRead.fromJson(Map<String, dynamic> json) {
    return QuranLastRead(
      surahNomor: SurahSummary._toInt(json['surahNomor']),
      surahNamaLatin: json['surahNamaLatin']?.toString() ?? '',
      surahNamaArab: json['surahNamaArab']?.toString() ?? '',
      ayahNomor: SurahSummary._toInt(json['ayahNomor']),
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
              DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'surahNomor': surahNomor,
        'surahNamaLatin': surahNamaLatin,
        'surahNamaArab': surahNamaArab,
        'ayahNomor': ayahNomor,
        'updatedAt': updatedAt.toIso8601String(),
      };
}

class QuranBookmark {
  final int surahNomor;
  final String surahNamaLatin;
  final int ayahNomor;
  final String teksArab;
  final String teksIndonesia;
  final DateTime createdAt;

  const QuranBookmark({
    required this.surahNomor,
    required this.surahNamaLatin,
    required this.ayahNomor,
    required this.teksArab,
    required this.teksIndonesia,
    required this.createdAt,
  });

  String get key => '${surahNomor}_$ayahNomor';

  factory QuranBookmark.fromJson(Map<String, dynamic> json) {
    return QuranBookmark(
      surahNomor: SurahSummary._toInt(json['surahNomor']),
      surahNamaLatin: json['surahNamaLatin']?.toString() ?? '',
      ayahNomor: SurahSummary._toInt(json['ayahNomor']),
      teksArab: json['teksArab']?.toString() ?? '',
      teksIndonesia: json['teksIndonesia']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
              DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'surahNomor': surahNomor,
        'surahNamaLatin': surahNamaLatin,
        'ayahNomor': ayahNomor,
        'teksArab': teksArab,
        'teksIndonesia': teksIndonesia,
        'createdAt': createdAt.toIso8601String(),
      };
}
