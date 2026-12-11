import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/services/push_notification_service.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:image_picker/image_picker.dart';

class PendingTicketService {
  static const String boxName = 'pending_tickets';
  static bool _isProcessing = false;

  /// Notifier reaktif jumlah antrian tiket offline untuk memperbarui OfflineBanner live.
  static final ValueNotifier<int> pendingCountNotifier = ValueNotifier<int>(0);

  /// Callback opsional saat ada antrian offline yang berhasil terkirim ke server.
  static void Function(int syncedCount)? onQueueSynced;

  static Future<void> init() async {
    await Hive.openBox(boxName);
    _syncPendingCount();
  }

  static void _syncPendingCount() {
    try {
      if (Hive.isBoxOpen(boxName)) {
        pendingCountNotifier.value = Hive.box(boxName).length;
      } else {
        pendingCountNotifier.value = 0;
      }
    } catch (_) {
      pendingCountNotifier.value = 0;
    }
  }

  /// Memasukkan tiket ke antrian lokal saat offline atau gagal jaringan.
  Future<void> enqueue(Map<String, dynamic> ticketPayload) async {
    if (!Hive.isBoxOpen(boxName)) {
      await Hive.openBox(boxName);
    }
    final box = Hive.box(boxName);
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    await box.put(id, ticketPayload);
    _syncPendingCount();
    debugPrint('Offline ticket enqueued with ID: $id. Total queue: ${box.length}');
  }

  /// Mengembalikan daftar ringkas tiket yang masih menunggu dikirim di antrian lokal.
  List<Map<String, dynamic>> getQueuedSummaries() {
    if (!Hive.isBoxOpen(boxName)) return const [];
    final box = Hive.box(boxName);
    final items = <Map<String, dynamic>>[];
    for (final key in box.keys) {
      final raw = box.get(key);
      if (raw is Map) {
        final payload = Map<String, dynamic>.from(raw);
        items.add({
          'queue_id': key.toString(),
          'unit_name': payload['unit_name']?.toString() ?? 'Layanan',
          'sub_unit_name': payload['sub_unit_name']?.toString() ?? 'Tiket Offline',
          'created_at': payload['created_at']?.toString() ?? '',
        });
      }
    }
    return items.reversed.toList();
  }

  /// Memproses semua tiket dalam antrian dan mengirimkan ke server.
  Future<int> processQueue() async {
    if (_isProcessing || !NetworkStatus.isOnline) return 0;
    _isProcessing = true;

    int syncedCount = 0;
    try {
      if (!Hive.isBoxOpen(boxName)) {
        return 0;
      }
      final box = Hive.box(boxName);
      if (box.isEmpty) {
        _syncPendingCount();
        return 0;
      }

      final keys = box.keys.toList();
      final ticketService = TicketService();

      for (var key in keys) {
        if (!NetworkStatus.isOnline) break;

        final rawData = box.get(key);
        if (rawData == null) continue;

        final Map<String, dynamic> payload = Map<String, dynamic>.from(rawData as Map);
        final int subUnitId = int.tryParse(payload['sub_unit_id']?.toString() ?? '') ?? 0;
        if (subUnitId == 0) {
          await box.delete(key);
          _syncPendingCount();
          continue;
        }

        final Map<String, dynamic> formData = payload['form_data'] != null
            ? Map<String, dynamic>.from(payload['form_data'] as Map)
            : {};
        final String priority = payload['priority']?.toString() ?? 'normal';

        final Map<String, List<XFile>> attachments = {};
        if (payload['attachment_files'] != null) {
          final rawAttachments = Map<String, dynamic>.from(payload['attachment_files'] as Map);
          rawAttachments.forEach((fieldKey, filePaths) {
            if (filePaths is List) {
              final List<XFile> validFiles = [];
              for (var p in filePaths) {
                final pathStr = p.toString();
                if (pathStr.isNotEmpty && File(pathStr).existsSync()) {
                  validFiles.add(XFile(pathStr));
                }
              }
              if (validFiles.isNotEmpty) {
                attachments[fieldKey] = validFiles;
              }
            }
          });
        }

        final serviceName = payload['sub_unit_name'] ?? 'Layanan';
        debugPrint('Syncing offline ticket key $key to server...');
        final result = await ticketService.createTicket(
          subUnitId: subUnitId,
          formData: formData,
          priority: priority,
          attachments: attachments.isNotEmpty ? attachments : null,
        );

        if (result['success'] == true) {
          await box.delete(key);
          syncedCount++;
          _syncPendingCount();
          debugPrint('Successfully synced offline ticket key $key to server');

          await PushNotificationService.showNotificationAlert(
            title: 'Tiket Berhasil Terkirim',
            body: 'Tiket "$serviceName" yang dibuat saat offline telah berhasil terkirim ke server.',
            data: {'id': result['data']?['id']},
          );
        } else {
          final statusCode = result['statusCode'] as int?;
          final msg = result['message']?.toString() ?? '';
          final lowerMsg = msg.toLowerCase();
          debugPrint('Failed to sync ticket key $key (status: $statusCode): $msg');

          if (statusCode == 401 || lowerMsg.contains('unauthenticated')) {
            // Hentikan sinkronisasi sampai sesi diperbarui — jangan hapus data antrian
            break;
          }

          final isPermanentValidationError =
              statusCode == 400 ||
              statusCode == 403 ||
              statusCode == 404 ||
              statusCode == 422 ||
              lowerMsg.contains('tidak valid');

          if (isPermanentValidationError) {
            await box.delete(key);
            _syncPendingCount();
            await PushNotificationService.showNotificationAlert(
              title: 'Tiket Antrian Gagal Terkirim',
              body: 'Tiket "$serviceName" ditolak server: $msg',
            );
          }
          // Error jaringan/timeout/5xx tetap disimpan di antrian agar dicoba ulang otomatis.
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
      _syncPendingCount();
    }

    return syncedCount;
  }

  int get pendingCount {
    if (!Hive.isBoxOpen(boxName)) return 0;
    return Hive.box(boxName).length;
  }
}
