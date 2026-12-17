import 'dart:io';

import 'package:flutter/foundation.dart';

enum PendingTicketStatus {
  queued,
  syncing,
  failed,
  authRequired,
}

extension PendingTicketStatusX on PendingTicketStatus {
  String get wireValue {
    switch (this) {
      case PendingTicketStatus.queued:
        return 'queued';
      case PendingTicketStatus.syncing:
        return 'syncing';
      case PendingTicketStatus.failed:
        return 'failed';
      case PendingTicketStatus.authRequired:
        return 'auth_required';
    }
  }

  static PendingTicketStatus fromWire(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'syncing':
        return PendingTicketStatus.syncing;
      case 'failed':
        return PendingTicketStatus.failed;
      case 'auth_required':
      case 'authrequired':
        return PendingTicketStatus.authRequired;
      case 'queued':
      default:
        return PendingTicketStatus.queued;
    }
  }
}

class PendingAttachmentEntry {
  final String fieldKey;
  final String storedPath;
  final String originalName;
  final String? mimeType;
  final int sizeBytes;

  const PendingAttachmentEntry({
    required this.fieldKey,
    required this.storedPath,
    required this.originalName,
    this.mimeType,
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
        'field_key': fieldKey,
        'stored_path': storedPath,
        'original_name': originalName,
        if (mimeType != null && mimeType!.isNotEmpty) 'mime_type': mimeType,
        'size_bytes': sizeBytes,
      };

  factory PendingAttachmentEntry.fromMap(Map<dynamic, dynamic> raw) {
    final path = (raw['stored_path'] ?? raw['path'] ?? '').toString();
    final fallbackName =
        path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).lastOrNull ??
            'lampiran';
    final name = (raw['original_name'] ?? raw['name'] ?? fallbackName).toString();
    final rawSize = raw['size_bytes'];
    final sizeBytes = rawSize is int
        ? rawSize
        : int.tryParse(rawSize?.toString() ?? '') ?? 0;

    return PendingAttachmentEntry(
      fieldKey: (raw['field_key'] ?? '').toString(),
      storedPath: path,
      originalName: name.isNotEmpty ? name : fallbackName,
      mimeType: raw['mime_type']?.toString(),
      sizeBytes: sizeBytes,
    );
  }
}

class PendingTicketItem {
  final String queueId;
  final String? ownerKey;
  final int subUnitId;
  final String unitName;
  final String subUnitName;
  final String priority;
  final Map<String, dynamic> formData;
  final Map<String, String> fieldLabels;
  final List<PendingAttachmentEntry> attachments;
  final PendingTicketStatus status;
  final int retryCount;
  final String? lastError;
  final int? lastStatusCode;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PendingTicketItem({
    required this.queueId,
    this.ownerKey,
    required this.subUnitId,
    required this.unitName,
    required this.subUnitName,
    required this.priority,
    required this.formData,
    this.fieldLabels = const {},
    this.attachments = const [],
    this.status = PendingTicketStatus.queued,
    this.retryCount = 0,
    this.lastError,
    this.lastStatusCode,
    required this.createdAt,
    required this.updatedAt,
  });

  int get attachmentCount => attachments.length;

  bool get isRetryable => status == PendingTicketStatus.queued;

  bool get needsAttention =>
      status == PendingTicketStatus.failed ||
      status == PendingTicketStatus.authRequired;

  List<({String label, String value})> get previewLines {
    final result = <({String label, String value})>[];
    for (final entry in formData.entries) {
      if (result.length >= 2) break;
      final rawVal = entry.value;
      String formatted = '';
      if (rawVal is List) {
        formatted = rawVal.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).join(', ');
      } else if (rawVal is bool) {
        formatted = rawVal ? 'Ya' : 'Tidak';
      } else if (rawVal != null) {
        formatted = rawVal.toString().trim();
      }
      if (formatted.isEmpty) continue;
      final label = fieldLabels[entry.key]?.trim();
      result.add((
        label: (label != null && label.isNotEmpty) ? label : 'Detail',
        value: formatted,
      ));
    }
    return result;
  }

  PendingTicketItem copyWith({
    String? queueId,
    String? ownerKey,
    int? subUnitId,
    String? unitName,
    String? subUnitName,
    String? priority,
    Map<String, dynamic>? formData,
    Map<String, String>? fieldLabels,
    List<PendingAttachmentEntry>? attachments,
    PendingTicketStatus? status,
    int? retryCount,
    String? lastError,
    bool clearLastError = false,
    int? lastStatusCode,
    bool clearLastStatusCode = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PendingTicketItem(
      queueId: queueId ?? this.queueId,
      ownerKey: ownerKey ?? this.ownerKey,
      subUnitId: subUnitId ?? this.subUnitId,
      unitName: unitName ?? this.unitName,
      subUnitName: subUnitName ?? this.subUnitName,
      priority: priority ?? this.priority,
      formData: formData ?? this.formData,
      fieldLabels: fieldLabels ?? this.fieldLabels,
      attachments: attachments ?? this.attachments,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      lastStatusCode: clearLastStatusCode
          ? null
          : (lastStatusCode ?? this.lastStatusCode),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    final legacyAttachmentFiles = <String, List<String>>{};
    for (final entry in attachments) {
      legacyAttachmentFiles
          .putIfAbsent(entry.fieldKey, () => <String>[])
          .add(entry.storedPath);
    }

    return {
      'queue_id': queueId,
      if (ownerKey != null && ownerKey!.isNotEmpty) 'owner_key': ownerKey,
      'sub_unit_id': subUnitId,
      'unit_name': unitName,
      'sub_unit_name': subUnitName,
      'priority': priority,
      'form_data': Map<String, dynamic>.from(formData),
      'field_labels': Map<String, String>.from(fieldLabels),
      'attachments': attachments.map((e) => e.toMap()).toList(),
      'attachment_files': legacyAttachmentFiles,
      'status': status.wireValue,
      'retry_count': retryCount,
      if (lastError != null && lastError!.isNotEmpty) 'last_error': lastError,
      if (lastStatusCode != null) 'last_status_code': lastStatusCode,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory PendingTicketItem.fromMap(String key, Map<dynamic, dynamic> raw) {
    final queueId = (raw['queue_id'] ?? key).toString().trim();
    final ownerKey = raw['owner_key']?.toString().trim();
    final rawSubUnitId = raw['sub_unit_id'] ?? raw['subUnitId'];
    final subUnitId = rawSubUnitId is int
        ? rawSubUnitId
        : int.tryParse(rawSubUnitId?.toString() ?? '') ?? 0;

    final rawForm = raw['form_data'] ?? raw['formData'];
    final formData = rawForm is Map
        ? Map<String, dynamic>.from(
            rawForm.map((k, v) => MapEntry(k.toString(), v)),
          )
        : <String, dynamic>{};

    final rawLabels = raw['field_labels'];
    final fieldLabels = rawLabels is Map
        ? rawLabels.map((k, v) => MapEntry(k.toString(), v.toString()))
        : <String, String>{};

    final attachments = <PendingAttachmentEntry>[];
    final rawAttachments = raw['attachments'];
    if (rawAttachments is List) {
      for (final item in rawAttachments) {
        if (item is Map) {
          final parsed = PendingAttachmentEntry.fromMap(item);
          if (parsed.storedPath.isNotEmpty) {
            attachments.add(parsed);
          }
        }
      }
    } else {
      final legacyFiles = raw['attachment_files'] ?? raw['attachmentFiles'];
      if (legacyFiles is Map) {
        legacyFiles.forEach((fieldKey, filePaths) {
          if (filePaths is List) {
            for (final p in filePaths) {
              final pathStr = p.toString().trim();
              if (pathStr.isEmpty) continue;
              final name = pathStr
                      .split(RegExp(r'[/\\]'))
                      .where((s) => s.isNotEmpty)
                      .lastOrNull ??
                  'lampiran';
              attachments.add(
                PendingAttachmentEntry(
                  fieldKey: fieldKey.toString(),
                  storedPath: pathStr,
                  originalName: name,
                ),
              );
            }
          }
        });
      }
    }

    final rawRetry = raw['retry_count'];
    final retryCount = rawRetry is int
        ? rawRetry
        : int.tryParse(rawRetry?.toString() ?? '') ?? 0;

    final rawStatusCode = raw['last_status_code'];
    final lastStatusCode = rawStatusCode is int
        ? rawStatusCode
        : int.tryParse(rawStatusCode?.toString() ?? '');

    final createdAt = DateTime.tryParse(
          raw['created_at']?.toString() ?? '',
        ) ??
        DateTime.now();
    final updatedAt = DateTime.tryParse(
          raw['updated_at']?.toString() ?? '',
        ) ??
        createdAt;

    return PendingTicketItem(
      queueId: queueId.isNotEmpty ? queueId : key,
      ownerKey: (ownerKey != null && ownerKey.isNotEmpty) ? ownerKey : null,
      subUnitId: subUnitId,
      unitName: (raw['unit_name'] ?? 'Layanan').toString(),
      subUnitName: (raw['sub_unit_name'] ?? 'Tiket Offline').toString(),
      priority: (raw['priority'] ?? 'normal').toString(),
      formData: formData,
      fieldLabels: fieldLabels,
      attachments: attachments,
      status: PendingTicketStatusX.fromWire(raw['status']?.toString()),
      retryCount: retryCount,
      lastError: raw['last_error']?.toString(),
      lastStatusCode: lastStatusCode,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
