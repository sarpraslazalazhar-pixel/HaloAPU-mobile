enum DzikirPeriod { pagi, petang }

class DzikirItem {
  final int id;
  final String title;
  final String? titlePetang;
  final String? shortTitle;
  final String? shortTitlePetang;
  final String category;
  final String periodScope;
  final int targetCount;
  final String arabicPagi;
  final String? arabicPetang;
  final String latinPagi;
  final String? latinPetang;
  final String translationPagi;
  final String? translationPetang;
  final String reference;
  final String virtue;
  final String? countNote;
  final String? countNotePetang;

  const DzikirItem({
    required this.id,
    required this.title,
    this.titlePetang,
    this.shortTitle,
    this.shortTitlePetang,
    this.category = 'Dzikir & Doa',
    required this.periodScope,
    required this.targetCount,
    required this.arabicPagi,
    this.arabicPetang,
    required this.latinPagi,
    this.latinPetang,
    required this.translationPagi,
    this.translationPetang,
    required this.reference,
    required this.virtue,
    this.countNote,
    this.countNotePetang,
  });

  factory DzikirItem.fromJson(Map<String, dynamic> json) {
    return DzikirItem(
      id: _toInt(json['id']),
      title: json['title']?.toString() ?? '',
      titlePetang: json['titlePetang']?.toString(),
      shortTitle: json['shortTitle']?.toString(),
      shortTitlePetang: json['shortTitlePetang']?.toString(),
      category: json['category']?.toString() ?? 'Dzikir & Doa',
      periodScope: json['periodScope']?.toString() ?? 'both',
      targetCount: _toInt(json['targetCount'], fallback: 1),
      arabicPagi: json['arabicPagi']?.toString() ?? '',
      arabicPetang: json['arabicPetang']?.toString(),
      latinPagi: json['latinPagi']?.toString() ?? '',
      latinPetang: json['latinPetang']?.toString(),
      translationPagi: json['translationPagi']?.toString() ?? '',
      translationPetang: json['translationPetang']?.toString(),
      reference: json['reference']?.toString() ?? '',
      virtue: json['virtue']?.toString() ?? '',
      countNote: json['countNote']?.toString(),
      countNotePetang: json['countNotePetang']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (titlePetang != null) 'titlePetang': titlePetang,
        if (shortTitle != null) 'shortTitle': shortTitle,
        if (shortTitlePetang != null) 'shortTitlePetang': shortTitlePetang,
        'category': category,
        'periodScope': periodScope,
        'targetCount': targetCount,
        'arabicPagi': arabicPagi,
        if (arabicPetang != null) 'arabicPetang': arabicPetang,
        'latinPagi': latinPagi,
        if (latinPetang != null) 'latinPetang': latinPetang,
        'translationPagi': translationPagi,
        if (translationPetang != null) 'translationPetang': translationPetang,
        'reference': reference,
        'virtue': virtue,
        if (countNote != null) 'countNote': countNote,
        if (countNotePetang != null) 'countNotePetang': countNotePetang,
      };

  bool appliesTo(DzikirPeriod period) {
    final normalized = periodScope.trim().toLowerCase();
    if (normalized == 'both') return true;
    return period == DzikirPeriod.pagi
        ? normalized == 'pagi'
        : normalized == 'petang';
  }

  String arabicFor(DzikirPeriod period) {
    if (period == DzikirPeriod.petang &&
        arabicPetang != null &&
        arabicPetang!.trim().isNotEmpty) {
      return arabicPetang!;
    }
    return arabicPagi;
  }

  String latinFor(DzikirPeriod period) {
    if (period == DzikirPeriod.petang &&
        latinPetang != null &&
        latinPetang!.trim().isNotEmpty) {
      return latinPetang!;
    }
    return latinPagi;
  }

  String titleFor(DzikirPeriod period) {
    if (period == DzikirPeriod.petang &&
        titlePetang != null &&
        titlePetang!.trim().isNotEmpty) {
      return titlePetang!;
    }
    return title;
  }

  String shortTitleFor(DzikirPeriod period) {
    if (period == DzikirPeriod.petang &&
        shortTitlePetang != null &&
        shortTitlePetang!.trim().isNotEmpty) {
      return shortTitlePetang!;
    }
    if (shortTitle != null && shortTitle!.trim().isNotEmpty) {
      return shortTitle!;
    }
    return titleFor(period);
  }

  String? countNoteFor(DzikirPeriod period) {
    if (period == DzikirPeriod.petang &&
        countNotePetang != null &&
        countNotePetang!.trim().isNotEmpty) {
      return countNotePetang!;
    }
    return countNote;
  }

  String translationFor(DzikirPeriod period) {
    if (period == DzikirPeriod.petang &&
        translationPetang != null &&
        translationPetang!.trim().isNotEmpty) {
      return translationPetang!;
    }
    return translationPagi;
  }

  static bool isMilestone(int current, int target) {
    return current > 0 &&
        (current == target ||
            current % 33 == 0 ||
            (target >= 30 && current % 10 == 0));
  }

  static int _toInt(dynamic val, {int fallback = 0}) {
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? fallback;
    return fallback;
  }
}
