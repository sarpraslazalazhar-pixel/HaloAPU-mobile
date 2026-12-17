import 'dzikir_item_model.dart';

class PrayerCity {
  final String id;
  final String lokasi;

  const PrayerCity({
    required this.id,
    required this.lokasi,
  });

  factory PrayerCity.fromJson(Map<String, dynamic> json) {
    return PrayerCity(
      id: json['id']?.toString() ?? '',
      lokasi: json['lokasi']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'lokasi': lokasi,
      };

  String get displayName {
    final trimmed = lokasi.trim();
    if (trimmed.isEmpty) return '';
    return trimmed
        .split(RegExp(r'\s+'))
        .map((word) {
          if (word.isEmpty) return word;
          if (word.contains('.')) {
            return word
                .split('.')
                .map((part) => part.isEmpty
                    ? ''
                    : part.length == 1
                        ? part.toUpperCase()
                        : '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}')
                .join('.');
          }
          return '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}';
        })
        .join(' ');
  }

  static const PrayerCity defaultJakarta = PrayerCity(
    id: '1301',
    lokasi: 'KOTA JAKARTA',
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PrayerCity &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          lokasi == other.lokasi;

  @override
  int get hashCode => Object.hash(id, lokasi);
}

class NextPrayerInfo {
  final String name;
  final String time;
  final Duration remaining;
  final bool isTomorrow;

  const NextPrayerInfo({
    required this.name,
    required this.time,
    required this.remaining,
    this.isTomorrow = false,
  });

  String get countdownLabel {
    final totalMinutes = remaining.inMinutes;
    if (totalMinutes < 1) {
      return '< 1m lagi';
    }
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours > 0 && minutes > 0) {
      return '${hours}j ${minutes}m lagi';
    }
    if (hours > 0) {
      return '${hours}j lagi';
    }
    return '${minutes}m lagi';
  }
}

class DailyPrayerSchedule {
  final String dateKey;
  final String tanggalLabel;
  final String imsak;
  final String subuh;
  final String terbit;
  final String dhuha;
  final String dzuhur;
  final String ashar;
  final String maghrib;
  final String isya;

  const DailyPrayerSchedule({
    required this.dateKey,
    required this.tanggalLabel,
    required this.imsak,
    required this.subuh,
    required this.terbit,
    required this.dhuha,
    required this.dzuhur,
    required this.ashar,
    required this.maghrib,
    required this.isya,
  });

  factory DailyPrayerSchedule.fromJson(Map<String, dynamic> json) {
    return DailyPrayerSchedule(
      dateKey: (json['dateKey'] ?? json['date'])?.toString() ?? '',
      tanggalLabel:
          (json['tanggalLabel'] ?? json['tanggal'])?.toString() ?? '',
      imsak: json['imsak']?.toString() ?? '--:--',
      subuh: json['subuh']?.toString() ?? '--:--',
      terbit: json['terbit']?.toString() ?? '--:--',
      dhuha: json['dhuha']?.toString() ?? '--:--',
      dzuhur: json['dzuhur']?.toString() ?? '--:--',
      ashar: json['ashar']?.toString() ?? '--:--',
      maghrib: json['maghrib']?.toString() ?? '--:--',
      isya: json['isya']?.toString() ?? '--:--',
    );
  }

  Map<String, dynamic> toJson() => {
        'dateKey': dateKey,
        'tanggalLabel': tanggalLabel,
        'imsak': imsak,
        'subuh': subuh,
        'terbit': terbit,
        'dhuha': dhuha,
        'dzuhur': dzuhur,
        'ashar': ashar,
        'maghrib': maghrib,
        'isya': isya,
      };

  List<({String name, String time, bool isFardhu})> get orderedEntries => [
        (name: 'Imsak', time: imsak, isFardhu: false),
        (name: 'Subuh', time: subuh, isFardhu: true),
        (name: 'Terbit', time: terbit, isFardhu: false),
        (name: 'Dhuha', time: dhuha, isFardhu: false),
        (name: 'Dzuhur', time: dzuhur, isFardhu: true),
        (name: 'Ashar', time: ashar, isFardhu: true),
        (name: 'Maghrib', time: maghrib, isFardhu: true),
        (name: 'Isya', time: isya, isFardhu: true),
      ];

  NextPrayerInfo computeNextPrayer(
    DateTime now, {
    DailyPrayerSchedule? tomorrow,
  }) {
    final fardhuPrayers = [
      (name: 'Subuh', time: subuh),
      (name: 'Dzuhur', time: dzuhur),
      (name: 'Ashar', time: ashar),
      (name: 'Maghrib', time: maghrib),
      (name: 'Isya', time: isya),
    ];

    for (final entry in fardhuPrayers) {
      final parsed = _parseTimeOnDate(entry.time, now);
      if (parsed != null && parsed.isAfter(now)) {
        return NextPrayerInfo(
          name: entry.name,
          time: entry.time,
          remaining: parsed.difference(now),
          isTomorrow: false,
        );
      }
    }

    final nextSubuhTime = tomorrow?.subuh ?? subuh;
    final nextDayBase = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    final parsedTomorrowSubuh = _parseTimeOnDate(nextSubuhTime, nextDayBase) ??
        nextDayBase.add(const Duration(hours: 4, minutes: 30));

    return NextPrayerInfo(
      name: 'Subuh',
      time: nextSubuhTime,
      remaining: parsedTomorrowSubuh.difference(now),
      isTomorrow: true,
    );
  }

  static int? parseMinutes(String hhmm) {
    final parts = hhmm.trim().split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return hour * 60 + minute;
  }

  static DateTime? _parseTimeOnDate(String hhmm, DateTime baseDate) {
    final minutesOfDay = parseMinutes(hhmm);
    if (minutesOfDay == null) return null;
    return DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      minutesOfDay ~/ 60,
      minutesOfDay % 60,
    );
  }
}

/// Menentukan periode Dzikir Pagi vs Petang berdasarkan waktu Subuh & Ashar
/// pada jadwal shalat hari ini (fallback 04:00-15:00 bila jadwal belum tersedia).
DzikirPeriod resolveDzikirPeriodForSchedule(
  DateTime now, {
  DailyPrayerSchedule? schedule,
}) {
  final nowMinutes = now.hour * 60 + now.minute;
  if (schedule != null) {
    final subuhMinutes = DailyPrayerSchedule.parseMinutes(schedule.subuh);
    final asharMinutes = DailyPrayerSchedule.parseMinutes(schedule.ashar);
    if (subuhMinutes != null &&
        asharMinutes != null &&
        asharMinutes > subuhMinutes) {
      return (nowMinutes >= subuhMinutes && nowMinutes < asharMinutes)
          ? DzikirPeriod.pagi
          : DzikirPeriod.petang;
    }
  }
  return (now.hour >= 4 && now.hour < 15)
      ? DzikirPeriod.pagi
      : DzikirPeriod.petang;
}
