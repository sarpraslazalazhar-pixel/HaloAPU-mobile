class MonitorCalendarModel {
  final String date;
  final List<MonitorCalendarItemModel> bookings;

  MonitorCalendarModel({
    required this.date,
    required this.bookings,
  });

  factory MonitorCalendarModel.fromJson(Map<String, dynamic> json) {
    var list = json['bookings'] as List? ?? [];
    List<MonitorCalendarItemModel> bookingList = list
        .whereType<Map>()
        .map((i) => MonitorCalendarItemModel.fromJson(Map<String, dynamic>.from(i)))
        .toList();

    return MonitorCalendarModel(
      date: json['date']?.toString() ?? '',
      bookings: bookingList,
    );
  }
}

class MonitorCalendarItemModel {
  final int id;
  final String namaAset;
  final String tipe;
  final String status;
  final String user;
  final String waktu;
  final String? waktuHariIni;
  final String? dayStartTime;
  final String? dayEndTime;
  final bool isMultiDay;
  final int? dayIndex;
  final int? totalDays;
  final bool isFullDay;
  final String? rawStart;
  final String? rawEnd;

  MonitorCalendarItemModel({
    required this.id,
    required this.namaAset,
    required this.tipe,
    required this.status,
    required this.user,
    required this.waktu,
    this.waktuHariIni,
    this.dayStartTime,
    this.dayEndTime,
    this.isMultiDay = false,
    this.dayIndex,
    this.totalDays,
    this.isFullDay = false,
    this.rawStart,
    this.rawEnd,
  });

  DateTime? get startDateTimeLocal {
    final raw = rawStart?.trim();
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  DateTime? get endDateTimeLocal {
    final raw = rawEnd?.trim();
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  bool get isInactiveStatus {
    final s = status.trim().toLowerCase();
    return s == 'batal' ||
        s == 'cancelled' ||
        s == 'rejected' ||
        s == 'reject' ||
        s == 'dibatalkan' ||
        s == 'selesai';
  }

  bool overlapsDate(DateTime date) {
    final start = startDateTimeLocal;
    final end = endDateTimeLocal;
    if (start == null || end == null) return false;
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    return start.isBefore(dayEnd) && end.isAfter(dayStart);
  }

  bool overlapsDateRange(DateTime startDate, DateTime endDate) {
    final start = startDateTimeLocal;
    final end = endDateTimeLocal;
    if (start == null || end == null) return false;
    final rangeStart = DateTime(startDate.year, startDate.month, startDate.day);
    final rangeEnd = DateTime(endDate.year, endDate.month, endDate.day)
        .add(const Duration(days: 1));
    return start.isBefore(rangeEnd) && end.isAfter(rangeStart);
  }

  String get dedupKey {
    if (id > 0) return 'id:$id';
    return 'raw:${namaAset.trim().toLowerCase()}|${user.trim().toLowerCase()}|$waktu|${rawStart ?? ''}|${rawEnd ?? ''}';
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }

  factory MonitorCalendarItemModel.fromJson(Map<String, dynamic> json) {
    final raw = json['waktu_raw'];
    final rawMap = raw is Map ? raw : null;
    final rawStart = rawMap?['start']?.toString();
    final rawEnd = rawMap?['end']?.toString();
    final parsedStart = rawStart != null ? DateTime.tryParse(rawStart)?.toLocal() : null;
    final parsedEnd = rawEnd != null ? DateTime.tryParse(rawEnd)?.toLocal() : null;
    final inferredMultiDay = parsedStart != null &&
        parsedEnd != null &&
        (parsedStart.year != parsedEnd.year ||
            parsedStart.month != parsedEnd.month ||
            parsedStart.day != parsedEnd.day) &&
        !(parsedEnd.hour == 0 &&
            parsedEnd.minute == 0 &&
            parsedEnd.second == 0 &&
            DateTime(parsedEnd.year, parsedEnd.month, parsedEnd.day)
                .difference(DateTime(parsedStart.year, parsedStart.month, parsedStart.day))
                .inDays <=
                1);

    return MonitorCalendarItemModel(
      id: _parseInt(json['id']) ?? 0,
      namaAset: json['nama_aset']?.toString() ?? '',
      tipe: json['tipe']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      user: json['user']?.toString() ?? '-',
      waktu: json['waktu']?.toString() ?? '',
      waktuHariIni: json['waktu_hari_ini']?.toString(),
      dayStartTime: json['day_start_time']?.toString(),
      dayEndTime: json['day_end_time']?.toString(),
      isMultiDay: json['is_multi_day'] == true ||
          json['is_multi_day'] == 1 ||
          inferredMultiDay,
      dayIndex: _parseInt(json['day_index']),
      totalDays: _parseInt(json['total_days']),
      isFullDay: json['is_full_day'] == true || json['is_full_day'] == 1,
      rawStart: rawStart,
      rawEnd: rawEnd,
    );
  }
}
