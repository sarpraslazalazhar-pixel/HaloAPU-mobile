import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';
import 'package:hive/hive.dart';
import 'package:image_picker/image_picker.dart';

class _ScriptedTicketAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options, int callIndex)
      handler;
  final List<RequestOptions> capturedOptions = [];
  int calls = 0;

  _ScriptedTicketAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    capturedOptions.add(options);
    return handler(options, calls);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late Directory supportDir;
  late Directory pickerTempDir;
  late List<({String title, String body})> alerts;
  String? currentOwner;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('haloapu_pending_hive_');
    supportDir =
        await Directory.systemTemp.createTemp('haloapu_pending_support_');
    pickerTempDir =
        await Directory.systemTemp.createTemp('haloapu_pending_picker_');
    Hive.init(hiveDir.path);
    await Hive.openBox(PendingTicketService.boxName);
    await CacheService.init();
  });

  setUp(() async {
    PendingTicketService.resetForTest();
    NetworkStatus.resetForTest();
    alerts = [];
    currentOwner = 'user:101';
    if (Hive.isBoxOpen(PendingTicketService.boxName)) {
      await Hive.box(PendingTicketService.boxName).clear();
    }
    final queueRoot = Directory(
      '${supportDir.path}/${PendingTicketService.queueFolderName}',
    );
    if (await queueRoot.exists()) {
      await queueRoot.delete(recursive: true);
    }
    PendingTicketService.setTestOverrides(
      storageDirProvider: () async => supportDir,
      ownerKeyProvider: () async => currentOwner,
      activeOwnerKey: currentOwner,
      alertHandler: ({
        required String title,
        required String body,
        Map<String, dynamic>? data,
      }) async {
        alerts.add((title: title, body: body));
      },
    );
  });

  tearDown(() {
    PendingTicketService.resetForTest();
    NetworkStatus.resetForTest();
  });

  tearDownAll(() async {
    await Hive.close();
    for (final dir in [hiveDir, supportDir, pickerTempDir]) {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  });

  TicketService buildService(_ScriptedTicketAdapter adapter) {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    dio.httpClientAdapter = adapter;
    return TicketService(dio: dio);
  }

  test(
      'enqueueTicket persists image and PDF attachments across original file deletion and uploads with X-Idempotency-Key',
      () async {
    final srcPdf = File('${pickerTempDir.path}/surat_izin.pdf');
    await srcPdf.writeAsBytes(utf8.encode('%PDF-1.4\nhello'));
    final srcDocx = File('${pickerTempDir.path}/laporan.docx');
    await srcDocx.writeAsBytes([0x50, 0x4B, 0x03, 0x04, 0x00]);

    final service = PendingTicketService();
    final saved = await service.enqueueTicket(
      subUnitId: 12,
      unitName: 'IT Support',
      subUnitName: 'Perbaikan Jaringan',
      priority: 'high',
      formData: {'5': 'WiFi lantai 2 mati'},
      fieldLabels: {'5': 'Deskripsi'},
      attachments: {
        '9': [
          XFile(srcPdf.path, name: 'surat_izin.pdf'),
          XFile(srcDocx.path, name: 'laporan.docx'),
        ],
      },
    );

    expect(saved.ownerKey, 'user:101');
    expect(saved.status, PendingTicketStatus.queued);
    expect(saved.attachmentCount, 2);
    expect(PendingTicketService.queueNotifier.value.length, 1);

    // Simulasikan OS membersihkan file cache picker sementara sebelum online
    await srcPdf.delete();
    await srcDocx.delete();
    expect(saved.attachments.every((a) => a.existsOnDisk), isTrue);

    final adapter = _ScriptedTicketAdapter((options, call) async {
      return ResponseBody.fromString(
        jsonEncode({
          'data': {'id': 999},
          'message': 'Tiket berhasil dibuat',
        }),
        201,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );
    });

    final syncService = PendingTicketService(
      ticketService: buildService(adapter),
      storageDirProvider: () async => supportDir,
      ownerKeyProvider: () async => currentOwner,
    );

    final synced = await syncService.processQueue();
    expect(synced, 1);
    expect(adapter.calls, 1);
    expect(
      adapter.capturedOptions.first.headers['X-Idempotency-Key'],
      saved.queueId,
    );
    expect(adapter.capturedOptions.first.data, isA<FormData>());
    expect(PendingTicketService.queueNotifier.value, isEmpty);
    expect(
      Directory('${supportDir.path}/offline_queue/${saved.queueId}').existsSync(),
      isFalse,
    );
    expect(alerts.length, 1);
    expect(alerts.first.title, 'Tiket Berhasil Terkirim');
  });

  test('keeps queued item and increments retryCount on transient 503 or network error', () async {
    final service = PendingTicketService();
    final saved = await service.enqueueTicket(
      subUnitId: 3,
      unitName: 'Umum',
      subUnitName: 'Kebersihan',
      priority: 'normal',
      formData: {'1': 'Butuh pembersihan ruang rapat'},
    );

    final adapter = _ScriptedTicketAdapter((options, call) async {
      throw DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 503,
          data: {'message': 'Server sibuk'},
        ),
        type: DioExceptionType.badResponse,
      );
    });

    final syncService = PendingTicketService(
      ticketService: buildService(adapter),
      storageDirProvider: () async => supportDir,
      ownerKeyProvider: () async => currentOwner,
    );

    final synced = await syncService.processQueue();
    expect(synced, 0);

    final items = syncService.getQueuedItems();
    expect(items.length, 1);
    expect(items.first.queueId, saved.queueId);
    expect(items.first.status, PendingTicketStatus.queued);
    expect(items.first.retryCount, 1);
    expect(items.first.lastStatusCode, 503);
  });

  test('marks 401 as authRequired without deleting queued item and preserves across session expiry', () async {
    final service = PendingTicketService();
    final saved = await service.enqueueTicket(
      subUnitId: 7,
      unitName: 'GA',
      subUnitName: 'Booking Ruangan',
      priority: 'normal',
      formData: {'2': 'Ruang Nusantara'},
    );

    final adapter = _ScriptedTicketAdapter((options, call) async {
      throw DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 401,
          data: {'message': 'Unauthenticated'},
        ),
        type: DioExceptionType.badResponse,
      );
    });

    final syncService = PendingTicketService(
      ticketService: buildService(adapter),
      storageDirProvider: () async => supportDir,
      ownerKeyProvider: () async => currentOwner,
    );

    final synced = await syncService.processQueue();
    expect(synced, 0);
    final items = syncService.getQueuedItems();
    expect(items.length, 1);
    expect(items.first.queueId, saved.queueId);
    expect(items.first.status, PendingTicketStatus.authRequired);
    expect(items.first.lastStatusCode, 401);
  });

  test('preserves 422 validation errors as failed and supports retryItem & deleteItem cleanup', () async {
    final srcFile = File('${pickerTempDir.path}/foto.jpg');
    await srcFile.writeAsBytes([0xFF, 0xD8, 0xFF, 0xE0]);

    final service = PendingTicketService();
    final saved = await service.enqueueTicket(
      subUnitId: 8,
      unitName: 'GA',
      subUnitName: 'Pinjam Kendaraan',
      priority: 'normal',
      formData: {'4': 'Innova'},
      attachments: {
        '10': [XFile(srcFile.path, name: 'foto.jpg')],
      },
    );

    var failValidation = true;
    final adapter = _ScriptedTicketAdapter((options, call) async {
      if (failValidation) {
        throw DioException(
          requestOptions: options,
          response: Response(
            requestOptions: options,
            statusCode: 422,
            data: {'message': 'Aset ini sudah dipesan pada jam tersebut.'},
          ),
          type: DioExceptionType.badResponse,
        );
      }
      return ResponseBody.fromString(
        jsonEncode({'data': {'id': 555}, 'message': 'OK'}),
        201,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );
    });

    final syncService = PendingTicketService(
      ticketService: buildService(adapter),
      storageDirProvider: () async => supportDir,
      ownerKeyProvider: () async => currentOwner,
    );

    await syncService.processQueue();
    final afterFail = syncService.getQueuedItems().single;
    expect(afterFail.status, PendingTicketStatus.failed);
    expect(afterFail.lastStatusCode, 422);
    expect(afterFail.lastError, contains('sudah dipesan'));
    expect(afterFail.attachments.single.existsOnDisk, isTrue);

    // Regular processQueue skips failed items unless retried manually
    expect(await syncService.processQueue(), 0);
    expect(adapter.calls, 1);

    // Retry item succeeds once validation issue resolved
    failValidation = false;
    final retrySynced = await syncService.retryItem(saved.queueId);
    expect(retrySynced, 1);
    expect(syncService.getQueuedItems(), isEmpty);
    expect(
      Directory('${supportDir.path}/offline_queue/${saved.queueId}').existsSync(),
      isFalse,
    );

    // deleteItem cleans up Hive + directory
    final second = await service.enqueueTicket(
      subUnitId: 8,
      unitName: 'GA',
      subUnitName: 'Pinjam Kendaraan',
      priority: 'normal',
      formData: {'4': 'Avanza'},
      attachments: {
        '10': [XFile(srcFile.path, name: 'foto.jpg')],
      },
    );
    expect(second.attachments.single.existsOnDisk, isTrue);
    await service.deleteItem(second.queueId);
    expect(service.getQueuedItems(), isEmpty);
    expect(
      Directory('${supportDir.path}/offline_queue/${second.queueId}').existsSync(),
      isFalse,
    );
  });

  test('reconcileForAuthenticatedOwner isolates multi-user queues and restores matching owner authRequired items', () async {
    final service = PendingTicketService();
    final srcFile = File('${pickerTempDir.path}/doc_user_a.pdf');
    await srcFile.writeAsBytes(utf8.encode('%PDF-1.4\nuserA'));

    final item = await service.enqueueTicket(
      subUnitId: 5,
      unitName: 'IT',
      subUnitName: 'Email Kantor',
      priority: 'normal',
      formData: {'1': 'Reset akun'},
      attachments: {
        '2': [XFile(srcFile.path, name: 'doc_user_a.pdf')],
      },
    );

    await service.preserveOwnedOnSessionExpired();
    expect(PendingTicketService.queueNotifier.value, isEmpty);

    final box = Hive.box(PendingTicketService.boxName);
    final storedAfterExpiry =
        PendingTicketItem.fromMap(item.queueId, box.get(item.queueId) as Map);
    expect(storedAfterExpiry.status, PendingTicketStatus.authRequired);

    // Same user re-logins -> restored to queued and visible
    await service.reconcileForAuthenticatedOwner('user:101');
    expect(service.getQueuedItems(ownerKey: 'user:101').length, 1);
    expect(
      service.getQueuedItems(ownerKey: 'user:101').single.status,
      PendingTicketStatus.queued,
    );

    // Foreign user logins -> previous owner's queue and files are purged
    await service.reconcileForAuthenticatedOwner('user:202');
    expect(box.isEmpty, isTrue);
    expect(
      Directory('${supportDir.path}/offline_queue/${item.queueId}').existsSync(),
      isFalse,
    );
  });

  test('backward compatibility reads legacy Hive map payload and syncs successfully', () async {
    final legacyFile = File('${pickerTempDir.path}/legacy.pdf');
    await legacyFile.writeAsBytes(utf8.encode('%PDF-1.4\nlegacy'));

    final box = Hive.box(PendingTicketService.boxName);
    await box.put('1700000000000', {
      'sub_unit_id': 9,
      'unit_name': 'IT',
      'sub_unit_name': 'Akses VPN',
      'priority': 'normal',
      'form_data': {'3': 'Butuh akses VPN'},
      'attachment_files': {
        '7': [legacyFile.path],
      },
      'created_at': '2026-12-16T10:00:00Z',
    });

    final adapter = _ScriptedTicketAdapter((options, call) async {
      return ResponseBody.fromString(
        jsonEncode({'data': {'id': 888}, 'message': 'OK'}),
        201,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );
    });

    final service = PendingTicketService(
      ticketService: buildService(adapter),
      storageDirProvider: () async => supportDir,
      ownerKeyProvider: () async => 'user:101',
    );
    final synced = await service.processQueue();
    expect(synced, 1);
    expect(box.isEmpty, isTrue);
  });
}
