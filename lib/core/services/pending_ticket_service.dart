import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/attachment_service.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/services/push_notification_service.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/storage/secure_storage_helper.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

typedef PendingAlertHandler = Future<void> Function({
  required String title,
  required String body,
  Map<String, dynamic>? data,
});

class PendingTicketService {
  static const String boxName = 'pending_tickets';
  static const String queueFolderName = 'offline_queue';
  static final Random _random = Random();

  static bool _isProcessing = false;
  static Future<int>? _activeProcessFuture;
  static String? _cachedOwnerKey;

  static TicketService? _testTicketService;
  static Future<Directory> Function()? _testStorageDirProvider;
  static Future<String?> Function()? _testOwnerKeyProvider;
  static PendingAlertHandler? _testAlertHandler;

  final TicketService? _ticketServiceOverride;
  final Future<Directory> Function()? _storageDirOverride;
  final Future<String?> Function()? _ownerKeyOverride;
  final PendingAlertHandler? _alertHandlerOverride;

  PendingTicketService({
    TicketService? ticketService,
    Future<Directory> Function()? storageDirProvider,
    Future<String?> Function()? ownerKeyProvider,
    PendingAlertHandler? alertHandler,
  })  : _ticketServiceOverride = ticketService,
        _storageDirOverride = storageDirProvider,
        _ownerKeyOverride = ownerKeyProvider,
        _alertHandlerOverride = alertHandler;

  /// Notifier reaktif jumlah antrian tiket offline untuk memperbarui OfflineBanner live.
  static final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);

  /// Notifier reaktif daftar item antrian offline milik pengguna aktif.
  static final ValueNotifier<List<PendingTicketItem>> queueNotifier =
      ValueNotifier<List<PendingTicketItem>>(const []);

  /// Callback opsional saat ada antrian offline yang berhasil terkirim ke server.
  static void Function(int syncedCount)? onQueueSynced;

  @visibleForTesting
  static void setTestOverrides({
    TicketService? ticketService,
    Future<Directory> Function()? storageDirProvider,
    Future<String?> Function()? ownerKeyProvider,
    PendingAlertHandler? alertHandler,
    String? activeOwnerKey,
  }) {
    _testTicketService = ticketService;
    _testStorageDirProvider = storageDirProvider;
    _testOwnerKeyProvider = ownerKeyProvider;
    _testAlertHandler = alertHandler;
    if (activeOwnerKey != null) {
      _cachedOwnerKey = activeOwnerKey;
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _isProcessing = false;
    _activeProcessFuture = null;
    _cachedOwnerKey = null;
    _testTicketService = null;
    _testStorageDirProvider = null;
    _testOwnerKeyProvider = null;
    _testAlertHandler = null;
    onQueueSynced = null;
    pendingCountNotifier.value = 0;
    queueNotifier.value = const [];
  }

  static Future<void> init() async {
    await Hive.openBox(boxName);
    await resolveCurrentOwnerKey();
    await _recoverStuckSyncingStates();
    _syncPendingState();
  }

  static Future<void> _recoverStuckSyncingStates() async {
    if (!Hive.isBoxOpen(boxName)) return;
    final box = Hive.box(boxName);
    for (final key in box.keys.toList()) {
      final raw = box.get(key);
      if (raw is! Map) continue;
      final item = PendingTicketItem.fromMap(key.toString(), raw);
      if (item.status == PendingTicketStatus.syncing) {
        await box.put(
          key,
          item
              .copyWith(
                status: PendingTicketStatus.queued,
                updatedAt: DateTime.now(),
              )
              .toMap(),
        );
      }
    }
  }

  static String? buildOwnerKey({
    required String? role,
    required Map<String, dynamic>? userData,
  }) {
    final cleanRole = role?.trim().toLowerCase() ?? '';
    if (cleanRole.isEmpty || userData == null) return null;
    final rawIdentity =
        userData['id'] ?? userData['email'] ?? userData['username'];
    final cleanId = rawIdentity?.toString().trim() ?? '';
    if (cleanId.isEmpty) return null;
    return '$cleanRole:$cleanId';
  }

  static Future<String?> resolveCurrentOwnerKey() async {
    if (_testOwnerKeyProvider != null) {
      _cachedOwnerKey = await _testOwnerKeyProvider!.call();
      return _cachedOwnerKey;
    }
    try {
      final role = await SafeSecureStorage.read('user_role');
      final rawUser = await SafeSecureStorage.read('user_data');
      Map<String, dynamic>? userMap;
      if (rawUser != null && rawUser.trim().isNotEmpty) {
        final decoded = jsonDecode(rawUser);
        if (decoded is Map) {
          userMap = Map<String, dynamic>.from(decoded);
        }
      }
      _cachedOwnerKey = buildOwnerKey(role: role, userData: userMap);
    } catch (_) {
      _cachedOwnerKey = null;
    }
    return _cachedOwnerKey;
  }

  Future<String?> _resolveOwnerKey() async {
    if (_ownerKeyOverride != null) {
      _cachedOwnerKey = await _ownerKeyOverride();
      return _cachedOwnerKey;
    }
    return resolveCurrentOwnerKey();
  }

  static List<PendingTicketItem> _readVisibleItems({String? ownerKey}) {
    if (!Hive.isBoxOpen(boxName)) return const [];
    final box = Hive.box(boxName);
    final items = <PendingTicketItem>[];
    for (final key in box.keys) {
      final raw = box.get(key);
      if (raw is! Map) continue;
      final item = PendingTicketItem.fromMap(key.toString(), raw);
      if (ownerKey != null &&
          ownerKey.isNotEmpty &&
          item.ownerKey != null &&
          item.ownerKey != ownerKey) {
        continue;
      }
      items.add(item);
    }
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  static void _syncPendingState({String? ownerKey}) {
    try {
      if (!Hive.isBoxOpen(boxName)) {
        queueNotifier.value = const [];
        pendingCountNotifier.value = 0;
        return;
      }
      final effectiveOwner = ownerKey ?? _cachedOwnerKey;
      final visible = _readVisibleItems(ownerKey: effectiveOwner);
      queueNotifier.value = List.unmodifiable(visible);
      pendingCountNotifier.value = visible.length;
    } catch (_) {
      queueNotifier.value = const [];
      pendingCountNotifier.value = 0;
    }
  }

  static String _generateQueueId() {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final rand = _random.nextInt(900000) + 100000;
    return 'q_${ts}_$rand';
  }

  static String _normalizePath(String path) => path.replaceAll('\\', '/');

  static String _joinPath(String parent, String child) {
    if (parent.endsWith('/') || parent.endsWith('\\')) {
      return '$parent$child';
    }
    return '$parent${Platform.pathSeparator}$child';
  }

  static String _sanitizeFileName(String raw) {
    final last = raw
        .trim()
        .split(RegExp(r'[/\\]'))
        .where((s) => s.isNotEmpty)
        .lastOrNull;
    final clean = (last ?? 'lampiran').replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return clean.isEmpty ? 'lampiran' : clean;
  }

  Future<Directory?> _getQueueRootDirectory({bool create = true}) async {
    if (kIsWeb) return null;
    try {
      final baseDir = await (_storageDirOverride ??
              _testStorageDirProvider ??
              getApplicationSupportDirectory)();
      final rootDir = Directory(_joinPath(baseDir.path, queueFolderName));
      if (create && !await rootDir.exists()) {
        await rootDir.create(recursive: true);
      }
      return rootDir;
    } catch (e) {
      debugPrint('PendingTicketService queue root dir unavailable: $e');
      return null;
    }
  }

  Future<void> _deleteQueueItemDirectory(String queueId) async {
    final rootDir = await _getQueueRootDirectory(create: false);
    if (rootDir == null) return;
    try {
      final itemDir = Directory(_joinPath(rootDir.path, queueId));
      if (await itemDir.exists()) {
        await itemDir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('Failed to clean queue directory "$queueId": $e');
    }
  }

  Future<List<PendingAttachmentEntry>> _persistAttachments({
    required String queueId,
    required Map<String, List<XFile>>? attachments,
  }) async {
    if (attachments == null || attachments.isEmpty) {
      await _deleteQueueItemDirectory(queueId);
      return const [];
    }

    final rootDir = await _getQueueRootDirectory(create: true);
    Directory? itemDir;
    if (rootDir != null) {
      itemDir = Directory(_joinPath(rootDir.path, queueId));
      if (!await itemDir.exists()) {
        await itemDir.create(recursive: true);
      }
    }

    final entries = <PendingAttachmentEntry>[];
    final keptPaths = <String>{};

    for (final mapEntry in attachments.entries) {
      final fieldKey = mapEntry.key;
      final files = mapEntry.value;
      for (var i = 0; i < files.length; i++) {
        final file = files[i];
        final rawName = file.name.trim().isNotEmpty
            ? file.name.trim()
            : file.path
                    .split(RegExp(r'[/\\]'))
                    .where((s) => s.isNotEmpty)
                    .lastOrNull ??
                'lampiran';
        final bytes = await file.readAsBytes();
        final mimeType = AttachmentService.resolveUploadMimeType(rawName, bytes);
        final normalizedName =
            AttachmentService.normalizeUploadFileName(rawName, mimeType);
        final safeName = _sanitizeFileName(normalizedName);

        String storedPath = file.path;
        if (itemDir != null) {
          final normalizedItemPrefix = '${_normalizePath(itemDir.path)}/';
          final isAlreadyInItemDir =
              _normalizePath(file.path).startsWith(normalizedItemPrefix) &&
                  File(file.path).existsSync();
          if (isAlreadyInItemDir) {
            storedPath = file.path;
          } else {
            final safeField = _sanitizeFileName(fieldKey);
            final targetPath = _joinPath(
              itemDir.path,
              '${safeField}_${i}_$safeName',
            );
            final targetFile = File(targetPath);
            await targetFile.writeAsBytes(bytes, flush: true);
            storedPath = targetFile.path;
          }
          keptPaths.add(_normalizePath(storedPath));
        }

        entries.add(
          PendingAttachmentEntry(
            fieldKey: fieldKey,
            storedPath: storedPath,
            originalName: normalizedName,
            mimeType: mimeType,
            sizeBytes: bytes.length,
          ),
        );
      }
    }

    // Hapus sisa file lama yang dibuang user saat mode edit antrean
    if (itemDir != null && await itemDir.exists()) {
      await for (final entity in itemDir.list()) {
        if (entity is File && !keptPaths.contains(_normalizePath(entity.path))) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    }

    return entries;
  }

  /// Menyimpan atau memperbarui tiket terstruktur beserta salinan persisten lampirannya.
  Future<PendingTicketItem> enqueueTicket({
    required int subUnitId,
    required String unitName,
    required String subUnitName,
    required String priority,
    required Map<String, dynamic> formData,
    Map<String, String> fieldLabels = const {},
    Map<String, List<XFile>>? attachments,
    String? existingQueueId,
  }) async {
    if (!Hive.isBoxOpen(boxName)) {
      await Hive.openBox(boxName);
    }
    final box = Hive.box(boxName);
    final queueId =
        (existingQueueId != null && existingQueueId.trim().isNotEmpty)
            ? existingQueueId.trim()
            : _generateQueueId();
    final existingRaw = box.get(queueId);
    final existingItem = existingRaw is Map
        ? PendingTicketItem.fromMap(queueId, existingRaw)
        : null;

    final ownerKey = await _resolveOwnerKey() ?? existingItem?.ownerKey;
    final persistedAttachments = await _persistAttachments(
      queueId: queueId,
      attachments: attachments,
    );
    final now = DateTime.now();

    final item = PendingTicketItem(
      queueId: queueId,
      ownerKey: ownerKey,
      subUnitId: subUnitId,
      unitName: unitName,
      subUnitName: subUnitName,
      priority: priority,
      formData: Map<String, dynamic>.from(formData),
      fieldLabels: Map<String, String>.from(fieldLabels),
      attachments: persistedAttachments,
      status: PendingTicketStatus.queued,
      retryCount: 0,
      lastError: null,
      lastStatusCode: null,
      createdAt: existingItem?.createdAt ?? now,
      updatedAt: now,
    );

    await box.put(queueId, item.toMap());
    _syncPendingState(ownerKey: ownerKey);
    debugPrint(
      'Offline ticket saved with ID: $queueId (attachments: ${persistedAttachments.length}).',
    );
    return item;
  }

  /// Alias pembaruan entri antrean dari mode Edit di Form.
  Future<PendingTicketItem> updateQueuedTicket({
    required String queueId,
    required int subUnitId,
    required String unitName,
    required String subUnitName,
    required String priority,
    required Map<String, dynamic> formData,
    Map<String, String> fieldLabels = const {},
    Map<String, List<XFile>>? attachments,
  }) {
    return enqueueTicket(
      existingQueueId: queueId,
      subUnitId: subUnitId,
      unitName: unitName,
      subUnitName: subUnitName,
      priority: priority,
      formData: formData,
      fieldLabels: fieldLabels,
      attachments: attachments,
    );
  }

  /// Memasukkan tiket ke antrian lokal (kompatibilitas panggilan payload map lama).
  Future<void> enqueue(Map<String, dynamic> ticketPayload) async {
    if (!Hive.isBoxOpen(boxName)) {
      await Hive.openBox(boxName);
    }
    final subUnitId = int.tryParse(
          (ticketPayload['sub_unit_id'] ?? ticketPayload['subUnitId'] ?? '')
              .toString(),
        ) ??
        0;
    final rawForm = ticketPayload['form_data'] ?? ticketPayload['formData'];
    final formData = rawForm is Map
        ? Map<String, dynamic>.from(
            rawForm.map((k, v) => MapEntry(k.toString(), v)),
          )
        : <String, dynamic>{};

    final rawFiles =
        ticketPayload['attachment_files'] ?? ticketPayload['attachmentFiles'];
    final attachments = <String, List<XFile>>{};
    if (rawFiles is Map) {
      rawFiles.forEach((fieldKey, filePaths) {
        if (filePaths is List) {
          final valid = <XFile>[];
          for (final p in filePaths) {
            final pathStr = p.toString().trim();
            if (pathStr.isNotEmpty && File(pathStr).existsSync()) {
              valid.add(XFile(pathStr));
            }
          }
          if (valid.isNotEmpty) {
            attachments[fieldKey.toString()] = valid;
          }
        }
      });
    }

    await enqueueTicket(
      subUnitId: subUnitId,
      unitName: (ticketPayload['unit_name'] ?? 'Layanan').toString(),
      subUnitName:
          (ticketPayload['sub_unit_name'] ?? 'Tiket Offline').toString(),
      priority: (ticketPayload['priority'] ?? 'normal').toString(),
      formData: formData,
      attachments: attachments.isNotEmpty ? attachments : null,
      existingQueueId: ticketPayload['queue_id']?.toString(),
    );
  }

  List<PendingTicketItem> getQueuedItems({String? ownerKey}) {
    return _readVisibleItems(ownerKey: ownerKey ?? _cachedOwnerKey);
  }

  /// Mengembalikan daftar ringkas tiket yang masih menunggu dikirim di antrian lokal.
  List<Map<String, dynamic>> getQueuedSummaries() {
    return getQueuedItems()
        .map(
          (item) => {
            'queue_id': item.queueId,
            'unit_name': item.unitName,
            'sub_unit_name': item.subUnitName,
            'created_at': item.createdAt.toIso8601String(),
            'status': item.status.wireValue,
            'attachment_count': item.attachmentCount,
            'last_error': item.lastError,
          },
        )
        .toList();
  }

  bool get hasRetryableItems =>
      queueNotifier.value.any((item) => item.status == PendingTicketStatus.queued);

  Future<void> _sendAlert({
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    final handler = _alertHandlerOverride ?? _testAlertHandler;
    if (handler != null) {
      await handler(title: title, body: body, data: data);
      return;
    }
    try {
      await PushNotificationService.showNotificationAlert(
        title: title,
        body: body,
        data: data,
      );
    } catch (e) {
      debugPrint('PendingTicketService notification alert error: $e');
    }
  }

  Future<int> retryItem(String queueId) async {
    if (_activeProcessFuture != null) {
      await _activeProcessFuture;
    }
    if (!Hive.isBoxOpen(boxName)) return 0;
    final box = Hive.box(boxName);
    final raw = box.get(queueId);
    if (raw is Map) {
      final item = PendingTicketItem.fromMap(queueId, raw);
      await box.put(
        queueId,
        item
            .copyWith(
              status: PendingTicketStatus.queued,
              clearLastError: true,
              clearLastStatusCode: true,
              updatedAt: DateTime.now(),
            )
            .toMap(),
      );
      _syncPendingState();
    }
    return processQueue(onlyQueueId: queueId, includeFailed: true);
  }

  Future<void> deleteItem(String queueId) async {
    if (!Hive.isBoxOpen(boxName)) return;
    final box = Hive.box(boxName);
    await box.delete(queueId);
    await _deleteQueueItemDirectory(queueId);
    _syncPendingState();
  }

  /// Dipanggil saat sesi berakhir (`401`):
  /// Hapus item legacy tanpa pemilik, namun pertahankan antrean milik user aktif
  /// dengan status `authRequired` agar tidak hilang sebelum login kembali.
  Future<void> preserveOwnedOnSessionExpired() async {
    if (Hive.isBoxOpen(boxName)) {
      final box = Hive.box(boxName);
      for (final key in box.keys.toList()) {
        final raw = box.get(key);
        if (raw is! Map) {
          await box.delete(key);
          continue;
        }
        final item = PendingTicketItem.fromMap(key.toString(), raw);
        if (item.ownerKey == null || item.ownerKey!.isEmpty) {
          await box.delete(key);
          await _deleteQueueItemDirectory(item.queueId);
        } else if (item.status != PendingTicketStatus.failed) {
          await box.put(
            key,
            item
                .copyWith(
                  status: PendingTicketStatus.authRequired,
                  updatedAt: DateTime.now(),
                )
                .toMap(),
          );
        }
      }
    }
    _cachedOwnerKey = null;
    queueNotifier.value = const [];
    pendingCountNotifier.value = 0;
  }

  /// Dipanggil setelah login berhasil:
  /// Bersihkan antrean milik akun berbeda, lalu pulihkan item `authRequired` milik akun ini.
  Future<void> reconcileForAuthenticatedOwner(String? ownerKey) async {
    _cachedOwnerKey = ownerKey;
    if (!Hive.isBoxOpen(boxName)) {
      _syncPendingState(ownerKey: ownerKey);
      return;
    }

    final box = Hive.box(boxName);
    for (final key in box.keys.toList()) {
      final raw = box.get(key);
      if (raw is! Map) {
        await box.delete(key);
        continue;
      }
      final item = PendingTicketItem.fromMap(key.toString(), raw);
      final isForeignOwner = item.ownerKey != null &&
          ownerKey != null &&
          item.ownerKey != ownerKey;
      if (isForeignOwner) {
        await box.delete(key);
        await _deleteQueueItemDirectory(item.queueId);
      } else if (item.status == PendingTicketStatus.authRequired) {
        await box.put(
          key,
          item
              .copyWith(
                status: PendingTicketStatus.queued,
                clearLastError: true,
                clearLastStatusCode: true,
                updatedAt: DateTime.now(),
              )
              .toMap(),
        );
      }
    }
    _syncPendingState(ownerKey: ownerKey);
  }

  /// Dipanggil saat logout manual: bersihkan seluruh antrean & salinan lampiran.
  Future<void> clearAllForLogout() async {
    _cachedOwnerKey = null;
    if (Hive.isBoxOpen(boxName)) {
      await Hive.box(boxName).clear();
    }
    final rootDir = await _getQueueRootDirectory(create: false);
    if (rootDir != null && await rootDir.exists()) {
      try {
        await rootDir.delete(recursive: true);
      } catch (e) {
        debugPrint('Failed to clear offline_queue directory: $e');
      }
    }
    queueNotifier.value = const [];
    pendingCountNotifier.value = 0;
  }

  /// Memproses semua tiket dalam antrian dan mengirimkan ke server.
  Future<int> processQueue({
    String? onlyQueueId,
    bool includeFailed = false,
  }) {
    if (_isProcessing) {
      return _activeProcessFuture ?? Future<int>.value(0);
    }
    if (!NetworkStatus.isOnline) {
      return Future<int>.value(0);
    }

    final future = _runProcessQueue(
      onlyQueueId: onlyQueueId,
      includeFailed: includeFailed,
    );
    _activeProcessFuture = future;
    return future;
  }

  Future<int> _runProcessQueue({
    String? onlyQueueId,
    bool includeFailed = false,
  }) async {
    _isProcessing = true;
    int syncedCount = 0;

    try {
      if (!Hive.isBoxOpen(boxName)) {
        return 0;
      }
      final box = Hive.box(boxName);
      if (box.isEmpty) {
        _syncPendingState();
        return 0;
      }

      final currentOwnerKey = await _resolveOwnerKey();
      final keys = onlyQueueId != null
          ? <dynamic>[onlyQueueId]
          : box.keys.toList();
      final ticketService =
          _ticketServiceOverride ?? _testTicketService ?? TicketService();

      for (final key in keys) {
        if (!NetworkStatus.isOnline) break;

        final rawData = box.get(key);
        if (rawData is! Map) {
          if (rawData != null) await box.delete(key);
          continue;
        }

        final item = PendingTicketItem.fromMap(key.toString(), rawData);
        if (item.subUnitId <= 0) {
          await box.delete(key);
          await _deleteQueueItemDirectory(item.queueId);
          continue;
        }

        if (item.ownerKey != null &&
            currentOwnerKey != null &&
            item.ownerKey != currentOwnerKey) {
          continue;
        }

        if (!includeFailed && item.status == PendingTicketStatus.failed) {
          continue;
        }

        // Tandai sedang dikirim
        await box.put(
          key,
          item
              .copyWith(
                status: PendingTicketStatus.syncing,
                updatedAt: DateTime.now(),
              )
              .toMap(),
        );
        _syncPendingState(ownerKey: currentOwnerKey);

        final Map<String, List<XFile>> attachments = {};
        for (final entry in item.attachments) {
          if (entry.storedPath.isNotEmpty && File(entry.storedPath).existsSync()) {
            attachments
                .putIfAbsent(entry.fieldKey, () => <XFile>[])
                .add(
                  XFile(
                    entry.storedPath,
                    name: entry.originalName,
                    mimeType: entry.mimeType,
                  ),
                );
          }
        }

        debugPrint('Syncing offline ticket ${item.queueId} to server...');
        final result = await ticketService.createTicket(
          subUnitId: item.subUnitId,
          formData: item.formData,
          priority: item.priority,
          attachments: attachments.isNotEmpty ? attachments : null,
          idempotencyKey: item.queueId,
        );

        if (result['success'] == true) {
          await box.delete(key);
          await _deleteQueueItemDirectory(item.queueId);
          syncedCount++;
          _syncPendingState(ownerKey: currentOwnerKey);
          debugPrint('Successfully synced offline ticket ${item.queueId}');

          await _sendAlert(
            title: 'Tiket Berhasil Terkirim',
            body:
                'Tiket "${item.subUnitName}" yang dibuat saat offline telah berhasil terkirim ke server.',
            data: {'id': result['data']?['id']},
          );
          continue;
        }

        final statusCode = result['statusCode'] as int?;
        final msg = result['message']?.toString() ?? 'Gagal mengirim tiket';
        final lowerMsg = msg.toLowerCase();
        debugPrint(
          'Failed to sync ticket ${item.queueId} (status: $statusCode): $msg',
        );

        if (statusCode == 401 || lowerMsg.contains('unauthenticated')) {
          await box.put(
            key,
            item
                .copyWith(
                  status: PendingTicketStatus.authRequired,
                  lastError: msg,
                  lastStatusCode: 401,
                  updatedAt: DateTime.now(),
                )
                .toMap(),
          );
          _syncPendingState(ownerKey: currentOwnerKey);
          break;
        }

        final isPermanentValidationError = statusCode == 400 ||
            statusCode == 403 ||
            statusCode == 404 ||
            statusCode == 422 ||
            lowerMsg.contains('tidak valid');

        if (isPermanentValidationError) {
          await box.put(
            key,
            item
                .copyWith(
                  status: PendingTicketStatus.failed,
                  lastError: msg,
                  lastStatusCode: statusCode,
                  updatedAt: DateTime.now(),
                )
                .toMap(),
          );
          _syncPendingState(ownerKey: currentOwnerKey);
          await _sendAlert(
            title: 'Tiket Antrian Perlu Diperbaiki',
            body: 'Tiket "${item.subUnitName}" perlu ditinjau: $msg',
          );
        } else {
          await box.put(
            key,
            item
                .copyWith(
                  status: PendingTicketStatus.queued,
                  retryCount: item.retryCount + 1,
                  lastError: msg,
                  lastStatusCode: statusCode,
                  updatedAt: DateTime.now(),
                )
                .toMap(),
          );
          _syncPendingState(ownerKey: currentOwnerKey);
        }
      }

      if (syncedCount > 0) {
        await CacheService.removeByPrefix('ticket_list_');
        onQueueSynced?.call(syncedCount);
      }
    } catch (e) {
      debugPrint('Error processing pending ticket queue: $e');
    } finally {
      _isProcessing = false;
      _activeProcessFuture = null;
      _syncPendingState();
    }

    return syncedCount;
  }

  int get pendingCount => queueNotifier.value.length;
}
