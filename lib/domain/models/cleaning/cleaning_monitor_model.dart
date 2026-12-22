import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_log_model.dart';

class CleaningMonitorSummary {
  final int total;
  final int completedOnTime;
  final int completedLate;
  final int inProgress;
  final int missed;

  const CleaningMonitorSummary({
    this.total = 0,
    this.completedOnTime = 0,
    this.completedLate = 0,
    this.inProgress = 0,
    this.missed = 0,
  });

  factory CleaningMonitorSummary.fromJson(Map<String, dynamic> json) {
    int parse(dynamic raw) =>
        raw is int ? raw : int.tryParse(raw?.toString() ?? '') ?? 0;

    return CleaningMonitorSummary(
      total: parse(json['total']),
      completedOnTime: parse(json['completed_on_time']),
      completedLate: parse(json['completed_late']),
      inProgress: parse(json['in_progress']),
      missed: parse(json['missed']),
    );
  }
}

class CleaningMonitorResponse {
  final CleaningMonitorSummary summary;
  final List<CleaningLogModel> items;
  final String dateFrom;
  final String dateTo;

  const CleaningMonitorResponse({
    required this.summary,
    this.items = const [],
    this.dateFrom = '',
    this.dateTo = '',
  });

  factory CleaningMonitorResponse.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['summary'];
    final rawItems = json['items'];
    final rawFilters = json['filters'];
    final filtersMap =
        rawFilters is Map ? Map<String, dynamic>.from(rawFilters) : const {};

    return CleaningMonitorResponse(
      summary: CleaningMonitorSummary.fromJson(
        rawSummary is Map ? Map<String, dynamic>.from(rawSummary) : const {},
      ),
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) =>
                  CleaningLogModel.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      dateFrom: filtersMap['date_from']?.toString() ?? '',
      dateTo: filtersMap['date_to']?.toString() ?? '',
    );
  }
}
