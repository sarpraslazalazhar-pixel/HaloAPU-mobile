import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_log_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_schedule_model.dart';

class CleaningAreaModel {
  final int id;
  final int? parentId;
  final String? parentName;
  final String name;
  final String fullName;
  final String? code;
  final String? floorOrBuilding;
  final String? description;
  final bool isActive;

  const CleaningAreaModel({
    required this.id,
    this.parentId,
    this.parentName,
    required this.name,
    required this.fullName,
    this.code,
    this.floorOrBuilding,
    this.description,
    this.isActive = true,
  });

  factory CleaningAreaModel.fromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString() ?? '';
    final parentName = json['parent_name']?.toString();
    final rawFull = json['full_name']?.toString();
    final fullName = (rawFull != null && rawFull.isNotEmpty)
        ? rawFull
        : (parentName != null && parentName.isNotEmpty
            ? '$parentName › $name'
            : name);

    return CleaningAreaModel(
      id: _toInt(json['id']) ?? 0,
      parentId: _toInt(json['parent_id']),
      parentName: parentName,
      name: name,
      fullName: fullName,
      code: json['code']?.toString(),
      floorOrBuilding: json['floor_or_building']?.toString(),
      description: json['description']?.toString(),
      isActive: json['is_active'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'parent_id': parentId,
        'parent_name': parentName,
        'name': name,
        'full_name': fullName,
        'code': code,
        'floor_or_building': floorOrBuilding,
        'description': description,
        'is_active': isActive,
      };
}

class CleaningLastStatus {
  final String status;
  final String? completedAt;
  final int? durationSeconds;
  final String? obName;

  const CleaningLastStatus({
    required this.status,
    this.completedAt,
    this.durationSeconds,
    this.obName,
  });

  factory CleaningLastStatus.fromJson(Map<String, dynamic> json) {
    final ob = json['ob'];
    return CleaningLastStatus(
      status: json['status']?.toString() ?? '',
      completedAt: json['completed_at']?.toString(),
      durationSeconds: _toInt(json['duration_seconds']),
      obName: ob is Map ? ob['name']?.toString() : null,
    );
  }
}

class CleaningSubAreaSummary {
  final CleaningAreaModel area;
  final CleaningLastStatus? lastCleaning;

  const CleaningSubAreaSummary({
    required this.area,
    this.lastCleaning,
  });

  factory CleaningSubAreaSummary.fromJson(Map<String, dynamic> json) {
    final rawArea = json['area'];
    final rawLast = json['last_cleaning'];

    return CleaningSubAreaSummary(
      area: CleaningAreaModel.fromJson(
        rawArea is Map ? Map<String, dynamic>.from(rawArea) : const {},
      ),
      lastCleaning: rawLast is Map
          ? CleaningLastStatus.fromJson(Map<String, dynamic>.from(rawLast))
          : null,
    );
  }
}

class CleaningScanResult {
  final String mode;
  final bool canSubmit;
  final CleaningAreaModel area;
  final List<CleaningSubAreaSummary> subAreas;
  final CleaningLogModel? lastCleaning;
  final List<CleaningScheduleModel> activeSchedules;
  final CleaningScheduleModel? selectedSchedule;
  final CleaningLogModel? activeLog;

  const CleaningScanResult({
    required this.mode,
    required this.canSubmit,
    required this.area,
    this.subAreas = const [],
    this.lastCleaning,
    this.activeSchedules = const [],
    this.selectedSchedule,
    this.activeLog,
  });

  bool get isChecklistMode => mode == 'checklist';
  bool get isReadonlyMode => mode != 'checklist';

  factory CleaningScanResult.fromJson(Map<String, dynamic> json) {
    final rawArea = json['area'];
    final rawSubAreas = json['sub_areas'];
    final rawLast = json['last_cleaning'];
    final rawSchedules = json['active_schedules'];
    final rawSelected = json['selected_schedule'];
    final rawActiveLog = json['active_log'];

    return CleaningScanResult(
      mode: json['mode']?.toString() ?? 'readonly',
      canSubmit: json['can_submit'] == true,
      area: CleaningAreaModel.fromJson(
        rawArea is Map ? Map<String, dynamic>.from(rawArea) : const {},
      ),
      subAreas: rawSubAreas is List
          ? rawSubAreas
              .whereType<Map>()
              .map((e) => CleaningSubAreaSummary.fromJson(
                    Map<String, dynamic>.from(e),
                  ))
              .toList()
          : const [],
      lastCleaning: rawLast is Map
          ? CleaningLogModel.fromJson(Map<String, dynamic>.from(rawLast))
          : null,
      activeSchedules: rawSchedules is List
          ? rawSchedules
              .whereType<Map>()
              .map((e) => CleaningScheduleModel.fromJson(
                    Map<String, dynamic>.from(e),
                  ))
              .toList()
          : const [],
      selectedSchedule: rawSelected is Map
          ? CleaningScheduleModel.fromJson(
              Map<String, dynamic>.from(rawSelected),
            )
          : null,
      activeLog: rawActiveLog is Map
          ? CleaningLogModel.fromJson(Map<String, dynamic>.from(rawActiveLog))
          : null,
    );
  }
}

int? _toInt(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  return int.tryParse(raw.toString());
}
