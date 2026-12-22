import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/services/pending_cleaning_service.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/pending_cleaning_model.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cleaning_queue_test_');
    Hive.init(tempDir.path);
    await Hive.openBox(PendingCleaningService.boxName);
    PendingCleaningService.resetForTest();
    PendingCleaningService.setTestOverrides(
      storageDirProvider: () async => tempDir,
      ownerKeyProvider: () async => 'admin:10',
      activeOwnerKey: 'admin:10',
    );
  });

  tearDown(() async {
    PendingCleaningService.resetForTest();
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('enqueues offline log with persisted WebP file and syncs cleanly', () async {
    final sourcePhoto = File('${tempDir.path}${Platform.pathSeparator}raw.webp');
    await sourcePhoto.writeAsBytes(const [82, 73, 70, 70]);

    final service = PendingCleaningService();
    final item = await service.enqueue(
      clientSubmissionId: 'sub-uuid-1',
      cleaningAreaId: 1,
      cleaningScheduleId: 2,
      areaName: 'Pantry',
      scheduleTitle: 'Pagi',
      scheduledDate: '2026-12-22',
      scannedAt: '2026-12-22 07:00:00',
      completedAt: '2026-12-22 07:12:30',
      items: const [
        {
          'cleaning_task_id': 11,
          'is_checked': true,
          'checked_at': '2026-12-22 07:05:10',
        }
      ],
      photos: [
        (path: sourcePhoto.path, fileName: 'foto.webp', cleaningTaskId: 11),
      ],
    );

    expect(PendingCleaningService.pendingCountNotifier.value, 1);
    expect(item.photos.single.existsOnDisk, isTrue);

    PendingCleaningService.setTestOverrides(
      storageDirProvider: () async => tempDir,
      ownerKeyProvider: () async => 'admin:10',
      activeOwnerKey: 'admin:10',
      submitFn: (_) async => {'success': true, 'statusCode': 201},
    );

    final synced = await service.processQueue(ignoreConnectivity: true);
    expect(synced, 1);
    expect(PendingCleaningService.pendingCountNotifier.value, 0);
    expect(item.photos.single.existsOnDisk, isFalse);
  });

  test('handles 401 as authRequired and 422 as failed', () async {
    final service = PendingCleaningService();
    await service.enqueue(
      clientSubmissionId: 'sub-401',
      cleaningAreaId: 1,
      cleaningScheduleId: 2,
      areaName: 'Toilet',
      scheduleTitle: 'Siang',
      scheduledDate: '2026-12-22',
      scannedAt: '2026-12-22 12:00:00',
      completedAt: '2026-12-22 12:05:00',
      items: const [],
    );

    PendingCleaningService.setTestOverrides(
      storageDirProvider: () async => tempDir,
      ownerKeyProvider: () async => 'admin:10',
      activeOwnerKey: 'admin:10',
      submitFn: (_) async => {
        'success': false,
        'statusCode': 401,
        'message': 'Unauthorized',
      },
    );
    await service.processQueue(ignoreConnectivity: true);
    expect(
      PendingCleaningService.queueNotifier.value.single.status,
      PendingCleaningStatus.authRequired,
    );

    await service.reconcileForAuthenticatedOwner('admin:10');
    expect(
      PendingCleaningService.queueNotifier.value.single.status,
      PendingCleaningStatus.queued,
    );

    PendingCleaningService.setTestOverrides(
      storageDirProvider: () async => tempDir,
      ownerKeyProvider: () async => 'admin:10',
      activeOwnerKey: 'admin:10',
      submitFn: (_) async => {
        'success': false,
        'statusCode': 422,
        'isRetryable': false,
        'message': 'Invalid',
      },
    );
    await service.processQueue(ignoreConnectivity: true);
    expect(
      PendingCleaningService.queueNotifier.value.single.status,
      PendingCleaningStatus.failed,
    );
  });
}
