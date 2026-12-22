import 'dart:io';

import 'package:flutter/foundation.dart';

enum PendingCleaningStatus {
  queued,
  syncing,
  failed,
  authRequired,
}

extension PendingCleaningStatusX on PendingCleaningStatus {
  String get wireValue {
    switch (this) {
      case PendingCleaningStatus.queued:
        return 'queued';
      case PendingCleaningStatus.syncing:
        return 'syncing';
      case PendingCleaningStatus.failed:
        return 'failed';
      case PendingCleaningStatus.authRequired:
        return 'auth_required';
    }
  }

  static PendingCleaningStatus fromWire(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'syncing':
        return PendingCleaningStatus.syncing;
      case 'failed':
        return PendingCleaningStatus.failed;
      case 'auth_required':
        return PendingCleaningStatus.authRequired;
      case 'queued':
      default:
        return PendingCleaningStatus.queued;
    }
  }
}

class PendingCleaningPhotoEntry {
  final String storedPath;
  final String originalName;
  final int? cleaningTaskId;
  final int sizeBytes;

  const PendingCleaningPhotoEntry({
    required this.storedPath,
    required this.originalName,
    this.cleaningTaskId,
    this.sizeBytes = 0,
  });

  bool get existsOnDisk {
    if (kIsWeb || storedPath.trim().isEmpty) return false;
    try {
      return File(storedPath).existsSync();
    } catch (_) {
      return false;
    }
  }

  Map<String, dynamic> toMap() => {
        'stored_path': storedPath,
        'original_name': originalName,
        'cleaning_task_id': cleaningTaskId,
        'size_bytes': sizeBytes,
      };

  factory PendingCleaningPhotoEntry.fromMap(Map<dynamic, dynamic> raw) {
    final taskRaw = raw['cleaning_task_id'];
    final sizeRaw = raw['size_bytes'];
    return PendingCleaningPhotoEntry(
      storedPath: (raw['stored_path'] ?? '').toString(),
      originalName: (raw['original_name'] ?? 'bukti.webp').toString(),
      cleaningTaskId:
          taskRaw is int ? taskRaw : int.tryParse(taskRaw?.toString() ?? ''),
      sizeBytes:
          sizeRaw is int ? sizeRaw : int.tryParse(sizeRaw?.toString() ?? '') ?? 0,
    );
  }
}

class PendingCleaningItem {
  final String clientSubmissionId;
  final String? ownerKey;
  final int cleaningAreaId;
  final int cleaningScheduleId;
  final String areaName;
  final String scheduleTitle;
  final String scheduledDate;
  final String scannedAt;
  final String completedAt;
  final String? notes;
  final List<Map<String, dynamic>> items;
  final List<PendingCleaningPhotoEntry> photos;
  final PendingCleaningStatus status;
  final int retryCount;
  final String? lastError;
  final int? lastStatusCode;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PendingCleaningItem({
    required this.clientSubmissionId,
    this.ownerKey,
    required this.cleaningAreaId,
    required this.cleaningScheduleId,
    required this.areaName,
    required this.scheduleTitle,
    required this.scheduledDate,
    required this.scannedAt,
    required this.completedAt,
    this.notes,
    this.items = const [],
    this.photos = const [],
    this.status = PendingCleaningStatus.queued,
    this.retryCount = 0,
    this.lastError,
    this.lastStatusCode,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isRetryable => status == PendingCleaningStatus.queued;

  PendingCleaningItem copyWith({
    PendingCleaningStatus? status,
    int? retryCount,
    String? lastError,
    bool clearError = false,
    int? lastStatusCode,
    DateTime? updatedAt,
  }) {
    return PendingCleaningItem(
      clientSubmissionId: clientSubmissionId,
      ownerKey: ownerKey,
      cleaningAreaId: cleaningAreaId,
      cleaningScheduleId: cleaningScheduleId,
      areaName: areaName,
      scheduleTitle: scheduleTitle,
      scheduledDate: scheduledDate,
      scannedAt: scannedAt,
      completedAt: completedAt,
      notes: notes,
      items: items,
      photos: photos,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      lastError: clearError ? null : (lastError ?? this.lastError),
      lastStatusCode: clearError ? null : (lastStatusCode ?? this.lastStatusCode),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'client_submission_id': clientSubmissionId,
        'owner_key': ownerKey,
        'cleaning_area_id': cleaningAreaId,
        'cleaning_schedule_id': cleaningScheduleId,
        'area_name': areaName,
        'schedule_title': scheduleTitle,
        'scheduled_date': scheduledDate,
        'scanned_at': scannedAt,
        'completed_at': completedAt,
        'notes': notes,
        'items': items,
        'photos': photos.map((p) => p.toMap()).toList(),
        'status': status.wireValue,
        'retry_count': retryCount,
        'last_error': lastError,
        'last_status_code': lastStatusCode,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory PendingCleaningItem.fromMap(String key, Map<dynamic, dynamic> raw) {
    int parseInt(dynamic v) =>
        v is int ? v : int.tryParse(v?.toString() ?? '') ?? 0;

    final rawItems = raw['items'];
    final rawPhotos = raw['photos'];

    return PendingCleaningItem(
      clientSubmissionId: (raw['client_submission_id'] ?? key).toString(),
      ownerKey: raw['owner_key']?.toString(),
      cleaningAreaId: parseInt(raw['cleaning_area_id']),
      cleaningScheduleId: parseInt(raw['cleaning_schedule_id']),
      areaName: (raw['area_name'] ?? '').toString(),
      scheduleTitle: (raw['schedule_title'] ?? '').toString(),
      scheduledDate: (raw['scheduled_date'] ?? '').toString(),
      scannedAt: (raw['scanned_at'] ?? '').toString(),
      completedAt: (raw['completed_at'] ?? '').toString(),
      notes: raw['notes']?.toString(),
      items: rawItems is List
          ? rawItems
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : const [],
      photos: rawPhotos is List
          ? rawPhotos
              .whereType<Map>()
              .map((e) => PendingCleaningPhotoEntry.fromMap(e))
              .toList()
          : const [],
      status: PendingCleaningStatusX.fromWire(raw['status']?.toString()),
      retryCount: parseInt(raw['retry_count']),
      lastError: raw['last_error']?.toString(),
      lastStatusCode: raw['last_status_code'] is int
          ? raw['last_status_code'] as int
          : int.tryParse(raw['last_status_code']?.toString() ?? ''),
      createdAt: DateTime.tryParse(raw['created_at']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(raw['updated_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}
