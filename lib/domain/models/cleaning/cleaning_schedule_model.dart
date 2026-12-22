import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_task_model.dart';

class CleaningScheduleModel {
  final int id;
  final String title;
  final String frequency;
  final String startTime;
  final String deadlineTime;
  final String? windowStart;
  final String? windowDeadline;
  final int? maxDurationMinutes;
  final int maxPhotos;
  final String status;
  final int? logId;
  final CleaningAreaModel? area;
  final List<CleaningTaskModel> tasks;

  const CleaningScheduleModel({
    required this.id,
    required this.title,
    required this.frequency,
    required this.startTime,
    required this.deadlineTime,
    this.windowStart,
    this.windowDeadline,
    this.maxDurationMinutes,
    required this.maxPhotos,
    required this.status,
    this.logId,
    this.area,
    this.tasks = const [],
  });

  String get shortWindow {
    final s = startTime.length >= 5 ? startTime.substring(0, 5) : startTime;
    final d =
        deadlineTime.length >= 5 ? deadlineTime.substring(0, 5) : deadlineTime;
    return '$s – $d';
  }

  bool get isCompleted =>
      status == 'completed_on_time' || status == 'completed_late';

  factory CleaningScheduleModel.fromJson(Map<String, dynamic> json) {
    final rawTasks = json['tasks'];
    final tasks = rawTasks is List
        ? rawTasks
            .whereType<Map>()
            .map((e) =>
                CleaningTaskModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <CleaningTaskModel>[];

    final rawArea = json['area'];
    final maxPhotos = _toInt(json['max_photos']) ?? tasks.length;

    return CleaningScheduleModel(
      id: _toInt(json['id']) ?? 0,
      title: json['title']?.toString() ?? '',
      frequency: json['frequency']?.toString() ?? 'daily',
      startTime: json['start_time']?.toString() ?? '00:00:00',
      deadlineTime: json['deadline_time']?.toString() ?? '23:59:59',
      windowStart: json['window_start']?.toString(),
      windowDeadline: json['window_deadline']?.toString(),
      maxDurationMinutes: _toInt(json['max_duration_minutes']),
      maxPhotos: maxPhotos,
      status: json['status']?.toString() ?? 'pending',
      logId: _toInt(json['log_id']),
      area: rawArea is Map
          ? CleaningAreaModel.fromJson(Map<String, dynamic>.from(rawArea))
          : null,
      tasks: tasks,
    );
  }
}

class CleaningTodaySummary {
  final int total;
  final int pending;
  final int inProgress;
  final int completedOnTime;
  final int completedLate;
  final int missed;

  const CleaningTodaySummary({
    this.total = 0,
    this.pending = 0,
    this.inProgress = 0,
    this.completedOnTime = 0,
    this.completedLate = 0,
    this.missed = 0,
  });

  int get completedTotal => completedOnTime + completedLate;

  factory CleaningTodaySummary.fromJson(Map<String, dynamic> json) {
    return CleaningTodaySummary(
      total: _toInt(json['total']) ?? 0,
      pending: _toInt(json['pending']) ?? 0,
      inProgress: _toInt(json['in_progress']) ?? 0,
      completedOnTime: _toInt(json['completed_on_time']) ?? 0,
      completedLate: _toInt(json['completed_late']) ?? 0,
      missed: _toInt(json['missed']) ?? 0,
    );
  }
}

class CleaningTodayResponse {
  final String date;
  final CleaningTodaySummary summary;
  final List<CleaningScheduleModel> items;

  const CleaningTodayResponse({
    required this.date,
    required this.summary,
    this.items = const [],
  });

  factory CleaningTodayResponse.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['summary'];
    final rawItems = json['items'];

    return CleaningTodayResponse(
      date: json['date']?.toString() ?? '',
      summary: CleaningTodaySummary.fromJson(
        rawSummary is Map ? Map<String, dynamic>.from(rawSummary) : const {},
      ),
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) =>
                  CleaningScheduleModel.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

int? _toInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  return int.tryParse(raw.toString());
}
