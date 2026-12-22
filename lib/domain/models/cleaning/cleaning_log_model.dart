import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';

class CleaningLogItemModel {
  final int cleaningTaskId;
  final String? name;
  final bool isChecked;
  final String? checkedAt;
  final String? notes;

  const CleaningLogItemModel({
    required this.cleaningTaskId,
    this.name,
    required this.isChecked,
    this.checkedAt,
    this.notes,
  });

  factory CleaningLogItemModel.fromJson(Map<String, dynamic> json) {
    return CleaningLogItemModel(
      cleaningTaskId: _toInt(json['cleaning_task_id']) ?? 0,
      name: json['name']?.toString(),
      isChecked: json['is_checked'] == true,
      checkedAt: json['checked_at']?.toString(),
      notes: json['notes']?.toString(),
    );
  }

  Map<String, dynamic> toSubmitJson() => {
        'cleaning_task_id': cleaningTaskId,
        'is_checked': isChecked,
        'checked_at': checkedAt,
        if (notes != null && notes!.trim().isNotEmpty) 'notes': notes!.trim(),
      };
}

class CleaningLogAttachmentModel {
  final int id;
  final int? cleaningTaskId;
  final String mimeType;
  final String? capturedAt;
  final String url;

  const CleaningLogAttachmentModel({
    required this.id,
    this.cleaningTaskId,
    required this.mimeType,
    this.capturedAt,
    required this.url,
  });

  factory CleaningLogAttachmentModel.fromJson(Map<String, dynamic> json) {
    return CleaningLogAttachmentModel(
      id: _toInt(json['id']) ?? 0,
      cleaningTaskId: _toInt(json['cleaning_task_id']),
      mimeType: json['mime_type']?.toString() ?? 'image/webp',
      capturedAt: json['captured_at']?.toString(),
      url: json['url']?.toString() ?? '',
    );
  }
}

class CleaningLogScheduleRef {
  final int id;
  final String title;
  final String startTime;
  final String deadlineTime;
  final int? maxDurationMinutes;

  const CleaningLogScheduleRef({
    required this.id,
    required this.title,
    required this.startTime,
    required this.deadlineTime,
    this.maxDurationMinutes,
  });

  factory CleaningLogScheduleRef.fromJson(Map<String, dynamic> json) {
    return CleaningLogScheduleRef(
      id: _toInt(json['id']) ?? 0,
      title: json['title']?.toString() ?? '',
      startTime: json['start_time']?.toString() ?? '',
      deadlineTime: json['deadline_time']?.toString() ?? '',
      maxDurationMinutes: _toInt(json['max_duration_minutes']),
    );
  }
}

class CleaningLogModel {
  final int id;
  final String? scheduledDate;
  final String status;
  final String? lateReason;
  final String? scannedAt;
  final String? completedAt;
  final int? durationSeconds;
  final bool isOfflineSubmission;
  final String? syncedAt;
  final String? notes;
  final CleaningAreaModel? area;
  final CleaningLogScheduleRef? schedule;
  final String? obName;
  final int photosCount;
  final int? checkedItemsCount;
  final int? totalItemsCount;
  final List<CleaningLogItemModel> items;
  final List<CleaningLogAttachmentModel> attachments;

  const CleaningLogModel({
    required this.id,
    this.scheduledDate,
    required this.status,
    this.lateReason,
    this.scannedAt,
    this.completedAt,
    this.durationSeconds,
    this.isOfflineSubmission = false,
    this.syncedAt,
    this.notes,
    this.area,
    this.schedule,
    this.obName,
    this.photosCount = 0,
    this.checkedItemsCount,
    this.totalItemsCount,
    this.items = const [],
    this.attachments = const [],
  });

  String get formattedDuration {
    final seconds = durationSeconds;
    if (seconds == null || seconds < 0) return '-';
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    String pad(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '${pad(h)}:${pad(m)}:${pad(s)}' : '${pad(m)}:${pad(s)}';
  }

  factory CleaningLogModel.fromJson(Map<String, dynamic> json) {
    final rawArea = json['area'];
    final rawSchedule = json['schedule'];
    final rawOb = json['ob'];
    final rawItems = json['items'];
    final rawAttachments = json['attachments'];

    return CleaningLogModel(
      id: _toInt(json['id']) ?? 0,
      scheduledDate: json['scheduled_date']?.toString(),
      status: json['status']?.toString() ?? 'in_progress',
      lateReason: json['late_reason']?.toString(),
      scannedAt: json['scanned_at']?.toString(),
      completedAt: json['completed_at']?.toString(),
      durationSeconds: _toInt(json['duration_seconds']),
      isOfflineSubmission: json['is_offline_submission'] == true,
      syncedAt: json['synced_at']?.toString(),
      notes: json['notes']?.toString(),
      area: rawArea is Map
          ? CleaningAreaModel.fromJson(Map<String, dynamic>.from(rawArea))
          : null,
      schedule: rawSchedule is Map
          ? CleaningLogScheduleRef.fromJson(
              Map<String, dynamic>.from(rawSchedule),
            )
          : null,
      obName: rawOb is Map ? rawOb['name']?.toString() : null,
      photosCount: _toInt(json['photos_count']) ?? 0,
      checkedItemsCount: _toInt(json['checked_items_count']),
      totalItemsCount: _toInt(json['total_items_count']),
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) =>
                  CleaningLogItemModel.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      attachments: rawAttachments is List
          ? rawAttachments
              .whereType<Map>()
              .map((e) => CleaningLogAttachmentModel.fromJson(
                    Map<String, dynamic>.from(e),
                  ))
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
