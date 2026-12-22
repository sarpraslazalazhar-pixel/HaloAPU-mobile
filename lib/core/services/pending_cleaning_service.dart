import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/data/api/api_client.dart';
import 'package:halo_apu_mobile/data/repositories/cleaning_repository.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/pending_cleaning_model.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';

typedef CleaningSubmitFn = Future<Map<String, dynamic>> Function(
  PendingCleaningItem item,
);

/// Antrean offline untuk submit checklist kebersihan OB (mengikuti pola PendingTicketService).
class PendingCleaningService {
  static const String boxName = 'pending_cleaning_logs';
  static const String queueFolderName = 'cleaning_offline_queue';

  static bool _isProcessing = false;
  static Future<int>? _activeProcessFuture;
  static String? _cachedOwnerKey;

  static CleaningSubmitFn? _testSubmitFn;
  static Future<Directory> Function()? _testStorageDirProvider;
  static Future<String?> Function()? _testOwnerKeyProvider;

  final CleaningSubmitFn? _submitFnOverride;
  final Future<Directory> Function()? _storageDirOverride;
  final Future<String?> Function()? _ownerKeyOverride;

  PendingCleaningService({
    CleaningSubmitFn? submitFn,
    Future<Directory> Function()? storageDirProvider,
    Future<String?> Function()? ownerKeyProvider,
  })  : _submitFnOverride = submitFn,
        _storageDirOverride = storageDirProvider,
        _ownerKeyOverride = ownerKeyProvider;

  static final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);
  static final ValueNotifier<List<PendingCleaningItem>> queueNotifier =
      ValueNotifier<List<PendingCleaningItem>>(const []);

  static void Function(int syncedCount)? onQueueSynced;

  @visibleForTesting
  static void setTestOverrides({
    CleaningSubmitFn? submitFn,
    Future<Directory> Function()? storageDirProvider,
    Future<String?> Function()? ownerKeyProvider,
    String? activeOwnerKey,
  }) {
    _testSubmitFn = submitFn;
    _testStorageDirProvider = storageDirProvider;
    _testOwnerKeyProvider = ownerKeyProvider;
    if (activeOwnerKey != null) {
      _cachedOwnerKey = activeOwnerKey;
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _isProcessing = false;
    _activeProcessFuture = null;
    _cachedOwnerKey = null;
    _testSubmitFn = null;
    _testStorageDirProvider = null;
    _testOwnerKeyProvider = null;
    onQueueSynced = null;
    pendingCountNotifier.value = 0;
    queueNotifier.value = const [];
  }

  static Future<void> init() async {
    await Hive.openBox(boxName);
    _cachedOwnerKey = await PendingTicketService.resolveCurrentOwnerKey();
    await _recoverStuckSyncingStates();
    _syncNotifiers();
  }

  static Future<void> _recoverStuckSyncingStates() async {
    if (!Hive.isBoxOpen(boxName)) return;
    final box = Hive.box(boxName);
    for (final key in box.keys.toList()) {
      final raw = box.get(key);
      if (raw is! Map) continue;
      final item = PendingCleaningItem.fromMap(key.toString(), raw);
      if (item.status == PendingCleaningStatus.syncing) {
        await box.put(
          key,
          item
              .copyWith(
                status: PendingCleaningStatus.queued,
                updatedAt: DateTime.now(),
              )
              .toMap(),
        );
      }
    }
  }

  Future<String?> _resolveOwnerKey() async {
    final override = _ownerKeyOverride ?? _testOwnerKeyProvider;
    if (override != null) {
      _cachedOwnerKey = await override();
      return _cachedOwnerKey;
    }
    _cachedOwnerKey = await PendingTicketService.resolveCurrentOwnerKey();
    return _cachedOwnerKey;
  }

  Future<Directory> _resolveBaseQueueDir() async {
    final provider = _storageDirOverride ?? _testStorageDirProvider;
    final base = provider != null
        ? await provider()
        : await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}$queueFolderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static List<PendingCleaningItem> _readVisibleItems({String? ownerKey}) {
    if (!Hive.isBoxOpen(boxName)) return const [];
    final box = Hive.box(boxName);
    final result = <PendingCleaningItem>[];
    for (final key in box.keys) {
      final raw = box.get(key);
      if (raw is! Map) continue;
      final item = PendingCleaningItem.fromMap(key.toString(), raw);
      if (ownerKey != null &&
          ownerKey.isNotEmpty &&
          item.ownerKey != null &&
          item.ownerKey != ownerKey) {
        continue;
      }
      result.add(item);
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  static void _syncNotifiers({String? ownerKey}) {
    if (!Hive.isBoxOpen(boxName)) {
      queueNotifier.value = const [];
      pendingCountNotifier.value = 0;
      return;
    }
    final items = _readVisibleItems(ownerKey: ownerKey ?? _cachedOwnerKey);
    queueNotifier.value = List.unmodifiable(items);
    pendingCountNotifier.value = items.length;
  }

  bool get hasRetryableItems {
    return queueNotifier.value.any((e) => e.isRetryable);
  }

  Future<PendingCleaningItem> enqueue({
    required String clientSubmissionId,
    required int cleaningAreaId,
    required int cleaningScheduleId,
    required String areaName,
    required String scheduleTitle,
    required String scheduledDate,
    required String scannedAt,
    required String completedAt,
    String? notes,
    required List<Map<String, dynamic>> items,
    List<({String path, String fileName, int? cleaningTaskId})> photos =
        const [],
    String? lastError,
  }) async {
    if (!Hive.isBoxOpen(boxName)) {
      await Hive.openBox(boxName);
    }
    final ownerKey = await _resolveOwnerKey();
    final queueBase = await _resolveBaseQueueDir();
    final itemDir =
        Directory('${queueBase.path}${Platform.pathSeparator}$clientSubmissionId');
    if (photos.isNotEmpty && !await itemDir.exists()) {
      await itemDir.create(recursive: true);
    }

    final persistedPhotos = <PendingCleaningPhotoEntry>[];
    for (final photo in photos) {
      final src = File(photo.path);
      if (!await src.exists()) continue;
      final dstPath = '${itemDir.path}${Platform.pathSeparator}${photo.fileName}';
      final copied = await src.copy(dstPath);
      final sizeBytes = await copied.length();
      persistedPhotos.add(
        PendingCleaningPhotoEntry(
          storedPath: copied.path,
          originalName: photo.fileName,
          cleaningTaskId: photo.cleaningTaskId,
          sizeBytes: sizeBytes,
        ),
      );
    }

    final now = DateTime.now();
    final entry = PendingCleaningItem(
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
      photos: persistedPhotos,
      status: PendingCleaningStatus.queued,
      lastError: lastError,
      createdAt: now,
      updatedAt: now,
    );

    await Hive.box(boxName).put(clientSubmissionId, entry.toMap());
    _syncNotifiers(ownerKey: ownerKey);
    return entry;
  }

  Future<void> remove(String clientSubmissionId) async {
    if (Hive.isBoxOpen(boxName)) {
      await Hive.box(boxName).delete(clientSubmissionId);
    }
    await _deleteItemDir(clientSubmissionId);
    _syncNotifiers();
  }

  Future<void> retryItem(String clientSubmissionId) async {
    if (!Hive.isBoxOpen(boxName)) return;
    final box = Hive.box(boxName);
    final raw = box.get(clientSubmissionId);
    if (raw is! Map) return;
    final item = PendingCleaningItem.fromMap(clientSubmissionId, raw);
    await box.put(
      clientSubmissionId,
      item
          .copyWith(
            status: PendingCleaningStatus.queued,
            clearError: true,
            updatedAt: DateTime.now(),
          )
          .toMap(),
    );
    _syncNotifiers();
    await processQueue();
  }

  Future<void> preserveOwnedOnSessionExpired() async {
    if (!Hive.isBoxOpen(boxName)) return;
    final box = Hive.box(boxName);
    for (final key in box.keys.toList()) {
      final raw = box.get(key);
      if (raw is! Map) continue;
      final item = PendingCleaningItem.fromMap(key.toString(), raw);
      if (item.status == PendingCleaningStatus.syncing) {
        await box.put(
          key,
          item
              .copyWith(
                status: PendingCleaningStatus.authRequired,
                updatedAt: DateTime.now(),
              )
              .toMap(),
        );
      }
    }
    _cachedOwnerKey = null;
    queueNotifier.value = const [];
    pendingCountNotifier.value = 0;
  }

  Future<void> clearAllForLogout() async {
    if (Hive.isBoxOpen(boxName)) {
      final box = Hive.box(boxName);
      for (final key in box.keys.toList()) {
        await _deleteItemDir(key.toString());
      }
      await box.clear();
    }
    _cachedOwnerKey = null;
    queueNotifier.value = const [];
    pendingCountNotifier.value = 0;
  }

  Future<void> reconcileForAuthenticatedOwner(String? ownerKey) async {
    _cachedOwnerKey = ownerKey;
    if (Hive.isBoxOpen(boxName)) {
      final box = Hive.box(boxName);
      for (final key in box.keys.toList()) {
        final raw = box.get(key);
        if (raw is! Map) continue;
        final item = PendingCleaningItem.fromMap(key.toString(), raw);
        if (item.ownerKey == ownerKey &&
            item.status == PendingCleaningStatus.authRequired) {
          await box.put(
            key,
            item
                .copyWith(
                  status: PendingCleaningStatus.queued,
                  clearError: true,
                  updatedAt: DateTime.now(),
                )
                .toMap(),
          );
        }
      }
    }
    _syncNotifiers(ownerKey: ownerKey);
  }

  Future<int> processQueue({bool ignoreConnectivity = false}) {
    if (_isProcessing) {
      return _activeProcessFuture ?? Future<int>.value(0);
    }
    if (!ignoreConnectivity && !NetworkStatus.isOnline) {
      return Future<int>.value(0);
    }

    _isProcessing = true;
    final future = _runQueue();
    _activeProcessFuture = future;
    return future;
  }

  Future<int> _runQueue() async {
    int syncedCount = 0;
    try {
      if (!Hive.isBoxOpen(boxName)) return 0;
      final ownerKey = await _resolveOwnerKey();
      final box = Hive.box(boxName);
      final candidates = _readVisibleItems(ownerKey: ownerKey)
          .where((item) => item.isRetryable)
          .toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final submit = _submitFnOverride ?? _testSubmitFn ?? _defaultSubmit;

      for (final item in candidates) {
        final syncing = item.copyWith(
          status: PendingCleaningStatus.syncing,
          updatedAt: DateTime.now(),
        );
        await box.put(item.clientSubmissionId, syncing.toMap());
        _syncNotifiers(ownerKey: ownerKey);

        final res = await submit(syncing);
        if (res['success'] == true) {
          await box.delete(item.clientSubmissionId);
          await _deleteItemDir(item.clientSubmissionId);
          syncedCount++;
        } else {
          final statusCode = res['statusCode'] as int?;
          final isRetryable = res['isRetryable'] == true;
          final nextStatus = statusCode == 401
              ? PendingCleaningStatus.authRequired
              : (isRetryable
                  ? PendingCleaningStatus.queued
                  : PendingCleaningStatus.failed);

          await box.put(
            item.clientSubmissionId,
            syncing
                .copyWith(
                  status: nextStatus,
                  retryCount: syncing.retryCount + 1,
                  lastError: res['message']?.toString(),
                  lastStatusCode: statusCode,
                  updatedAt: DateTime.now(),
                )
                .toMap(),
          );
          if (statusCode == 401 || isRetryable) {
            break;
          }
        }
        _syncNotifiers(ownerKey: ownerKey);
      }

      _syncNotifiers(ownerKey: ownerKey);
      if (syncedCount > 0) {
        onQueueSynced?.call(syncedCount);
      }
      return syncedCount;
    } finally {
      _isProcessing = false;
      _activeProcessFuture = null;
    }
  }

  Future<Map<String, dynamic>> _defaultSubmit(PendingCleaningItem item) async {
    final repo = CleaningRepository(ApiClient());
    return repo.submitChecklist(
      cleaningAreaId: item.cleaningAreaId,
      cleaningScheduleId: item.cleaningScheduleId,
      scheduledDate: item.scheduledDate,
      clientSubmissionId: item.clientSubmissionId,
      scannedAt: item.scannedAt,
      completedAt: item.completedAt,
      isOfflineSubmission: true,
      notes: item.notes,
      items: item.items,
      photos: item.photos
          .where((p) => p.existsOnDisk)
          .map((p) => (
                path: p.storedPath,
                fileName: p.originalName,
                cleaningTaskId: p.cleaningTaskId,
              ))
          .toList(),
    );
  }

  Future<void> _deleteItemDir(String clientSubmissionId) async {
    try {
      final base = await _resolveBaseQueueDir();
      final dir = Directory(
        '${base.path}${Platform.pathSeparator}$clientSubmissionId',
      );
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}
