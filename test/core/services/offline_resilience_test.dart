import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/utils/ticket_offline_filter.dart';
import 'package:halo_apu_mobile/data/api/api_client.dart';
import 'package:halo_apu_mobile/data/api/network_resilience.dart';
import 'package:halo_apu_mobile/data/repositories/monitor_repository.dart';
import 'package:halo_apu_mobile/data/repositories/notification_repository.dart';
import 'package:halo_apu_mobile/domain/models/notification_model.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/presentation/widgets/app_error_view.dart';
import 'package:halo_apu_mobile/presentation/widgets/offline_banner.dart';
import 'package:hive/hive.dart';

class _ScriptedHttpAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options, int callIndex)
      handler;
  int calls = 0;

  _ScriptedHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return handler(options, calls);
  }

  @override
  void close({bool force = false}) {}
}

class _FixedApiClient extends ApiClient {
  final Dio customDio;

  _FixedApiClient(this.customDio);

  @override
  Dio get dio => customDio;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('haloapu_offline_test_');
    Hive.init(tempDir.path);
    await CacheService.init();
  });

  setUp(() async {
    NetworkStatus.resetForTest();
    PendingTicketService.pendingCountNotifier.value = 0;
    await CacheService.clear();
  });

  tearDown(() {
    NetworkStatus.resetForTest();
    PendingTicketService.pendingCountNotifier.value = 0;
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('CacheService offline retention', () {
    test('cleanup preserves stale entries within 7-day retention and removes >7-day entries', () async {
      await CacheService.put('recent_tickets', [{'id': '1'}], ttlSeconds: 300);
      await CacheService.put('expired_tickets', [{'id': '2'}], ttlSeconds: 300);

      final box = Hive.box(CacheService.boxName);
      final nowMs = DateTime.now().millisecondsSinceEpoch;

      final recentEntry = Map<String, dynamic>.from(box.get('recent_tickets') as Map);
      recentEntry['timestamp'] = nowMs - const Duration(days: 2).inMilliseconds;
      await box.put('recent_tickets', recentEntry);

      final expiredEntry = Map<String, dynamic>.from(box.get('expired_tickets') as Map);
      expiredEntry['timestamp'] = nowMs - const Duration(days: 8).inMilliseconds;
      await box.put('expired_tickets', expiredEntry);

      await CacheService.cleanup();

      expect(CacheService.get('recent_tickets'), isNull);
      expect(CacheService.getStale('recent_tickets'), isNotNull);
      expect(CacheService.getStale('expired_tickets'), isNull);
    });

    test('ticketDetailKey normalizes dashed and stripped IDs identically', () {
      expect(
        CacheService.ticketDetailKey('160-864-583'),
        CacheService.ticketDetailKey('160864583'),
      );
    });
  });

  group('NetworkResilience GET retry and offline fast-fail', () {
    test('retries transient timeout on GET and succeeds on second attempt', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      final adapter = _ScriptedHttpAdapter((options, call) async {
        if (call == 1) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionTimeout,
          );
        }
        return ResponseBody.fromString(
          '{"ok":true}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      dio.httpClientAdapter = adapter;
      dio.interceptors.add(NetworkResilience.createInterceptor(dio));

      final res = await dio.get<Map<String, dynamic>>('/ping');
      expect(res.data?['ok'], isTrue);
      expect(adapter.calls, 2);
    });

    test('does not retry POST requests and fast-fails when offline', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      final adapter = _ScriptedHttpAdapter((options, call) async {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        );
      });
      dio.httpClientAdapter = adapter;
      dio.interceptors.add(NetworkResilience.createInterceptor(dio));

      await expectLater(dio.post<dynamic>('/tickets'), throwsA(isA<DioException>()));
      expect(adapter.calls, 1);

      NetworkStatus.setConnectivityOnline(false);
      await expectLater(dio.get<dynamic>('/tickets'), throwsA(isA<DioException>()));
      expect(adapter.calls, 1);
    });
  });

  group('Service, Monitor & Notification offline caching', () {
    test('TicketService caches services and form fields for offline access', () async {
      var failNetwork = false;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.httpClientAdapter = _ScriptedHttpAdapter((options, _) async {
        if (failNetwork) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        if (options.path == '/services') {
          return ResponseBody.fromString(
            jsonEncode({
              'data': [
                {
                  'id': 1,
                  'nama_unit': 'IT',
                  'sub_units': [
                    {'id': 10, 'nama_layanan': 'Perbaikan Laptop'},
                  ],
                },
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
        return ResponseBody.fromString(
          jsonEncode({
            'data': [
              {'id': 55, 'label': 'Kendala', 'tipe_field': 'teks_pendek', 'wajib': true},
            ],
          }),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final service = TicketService(dio: dio);
      final servicesOnline = await service.getServices();
      final fieldsOnline = await service.getFormFields(10);
      expect(servicesOnline['success'], isTrue);
      expect(fieldsOnline['success'], isTrue);

      failNetwork = true;
      final servicesOffline = await service.getServices(forceRefresh: true);
      final fieldsOffline = await service.getFormFields(10, forceRefresh: true);
      expect(servicesOffline['success'], isTrue);
      expect(servicesOffline['isOffline'], isTrue);
      expect((servicesOffline['data'] as List).length, 1);
      expect(fieldsOffline['success'], isTrue);
      expect(fieldsOffline['isOffline'], isTrue);
      expect((fieldsOffline['data'] as List).first['label'], 'Kendala');
    });

    test('TicketService.prewarmOfflineCatalog caches form fields for all sub_units when online', () async {
      final fetchedPaths = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.httpClientAdapter = _ScriptedHttpAdapter((options, _) async {
        fetchedPaths.add(options.path);
        if (options.path == '/services') {
          return ResponseBody.fromString(
            jsonEncode({
              'data': [
                {
                  'id': 1,
                  'nama_unit': 'IT',
                  'sub_units': [
                    {'id': 21, 'nama_layanan': 'Jaringan'},
                    {'id': 22, 'nama_layanan': 'Email'},
                  ],
                },
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          );
        }
        return ResponseBody.fromString(
          jsonEncode({
            'data': [
              {'id': 90, 'label': 'Detail', 'tipe_field': 'teks_pendek', 'wajib': true},
            ],
          }),
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      });

      final service = TicketService(dio: dio);
      await service.prewarmOfflineCatalog();

      expect(fetchedPaths, contains('/services'));
      expect(fetchedPaths, contains('/services/21/fields'));
      expect(fetchedPaths, contains('/services/22/fields'));
      expect(CacheService.get(CacheService.formFieldsKey(21)), isNotNull);
      expect(CacheService.get(CacheService.formFieldsKey(22)), isNotNull);

      // Calling prewarm again while fresh skips extra network requests
      fetchedPaths.clear();
      await service.prewarmOfflineCatalog();
      expect(fetchedPaths, isEmpty);
    });

    test('TicketService.getServices seeds embedded form_fields for immediate offline usage', () async {
      var failNetwork = false;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.httpClientAdapter = _ScriptedHttpAdapter((options, _) async {
        if (failNetwork) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        return ResponseBody.fromString(
          jsonEncode({
            'data': [
              {
                'id': 2,
                'nama_unit': 'Umum',
                'sub_units': [
                  {
                    'id': 77,
                    'nama_layanan': 'Perbaikan Lampu',
                    'form_fields': [
                      {
                        'id': 701,
                        'label': 'Lokasi Ruangan',
                        'tipe_field': 'teks_pendek',
                        'wajib': true,
                      },
                    ],
                  },
                ],
              },
            ],
          }),
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      });

      final service = TicketService(dio: dio);
      final servicesRes = await service.getServices();
      expect(servicesRes['success'], isTrue);

      failNetwork = true;
      final fieldsRes = await service.getFormFields(77);
      expect(fieldsRes['success'], isTrue);
      expect((fieldsRes['data'] as List).length, 1);
      expect((fieldsRes['data'] as List).first['label'], 'Lokasi Ruangan');
    });

    test('MonitorRepository and NotificationRepository serve cached data offline', () async {
      var failNetwork = false;
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
      dio.httpClientAdapter = _ScriptedHttpAdapter((options, _) async {
        if (failNetwork) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        if (options.path == '/monitor/assets') {
          return ResponseBody.fromString(
            jsonEncode({
              'data': [
                {'nama_aset': 'Ruang Rapat A', 'tipe': 'Ruangan', 'status': 'Tersedia'},
              ],
            }),
            200,
            headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
          );
        }
        return ResponseBody.fromString(
          jsonEncode({
            'data': [
              {
                'id': 'n1',
                'title': 'Tiket Diproses',
                'body': 'Tim sedang menangani',
                'type': 'ticket',
                'is_read': false,
                'created_at': '2026-12-11T08:00:00Z',
              },
            ],
            'meta': {'last_page': 1},
          }),
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      });

      final client = _FixedApiClient(dio);
      final monitorRepo = MonitorRepository(client);
      final notifRepo = NotificationRepository(client);

      expect((await monitorRepo.getAssets())['success'], isTrue);
      expect((await notifRepo.getNotifications())['success'], isTrue);

      failNetwork = true;
      final offlineMonitor = await monitorRepo.getAssets();
      final offlineNotifs = await notifRepo.getNotifications();

      expect(offlineMonitor['success'], isTrue);
      expect(offlineMonitor['isOffline'], isTrue);
      expect((offlineMonitor['data'] as List).first['nama_aset'], 'Ruang Rapat A');

      expect(offlineNotifs['success'], isTrue);
      expect(offlineNotifs['isOffline'], isTrue);
      expect((offlineNotifs['data'] as List<NotificationModel>).first.id, 'n1');
    });

    test('filterTicketsLocally filters cached tickets by status and search text', () {
      final tickets = [
        TicketModel(
          id: '101',
          title: 'Booking Innova Silver',
          description: '',
          category: 'Kendaraan',
          status: TicketStatus.processing,
          createdAt: DateTime(2026, 12, 11),
          requesterName: 'Andi',
        ),
        TicketModel(
          id: '102',
          title: 'Printer Error',
          description: '',
          category: 'IT',
          status: TicketStatus.solved,
          createdAt: DateTime(2026, 12, 11),
          requesterName: 'Budi',
        ),
      ];

      final filtered = filterTicketsLocally(
        tickets,
        statuses: ['on_proses'],
        searchQuery: 'innova',
      );
      expect(filtered.map((t) => t.id).toList(), ['101']);
    });
  });

  group('OfflineBanner and AppErrorView network feedback', () {
    testWidgets('OfflineBanner renders offline, weak signal, and pending sync states', (tester) async {
      final offlineNotifier = ConnectivityNotifier();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectivityProvider.overrideWith((_) {
              offlineNotifier.state = false;
              return offlineNotifier;
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: OfflineBanner(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Mode Offline'), findsOneWidget);

      offlineNotifier.state = true;
      NetworkStatus.setConnectivityOnline(true);
      NetworkStatus.reportSlowOrWeakSignal();
      await tester.pump();
      expect(find.textContaining('Sinyal internet lemah'), findsOneWidget);

      NetworkStatus.reportFastSuccess();
      PendingTicketService.pendingCountNotifier.value = 2;
      await tester.pump();
      expect(find.textContaining('2 tiket menunggu dikirim otomatis'), findsOneWidget);
      expect(find.text('Kirim'), findsOneWidget);
    });

    testWidgets('AppErrorView shows clear offline/network state on connection failures', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppErrorView(
              error: 'Koneksi internet terputus. Menampilkan data tersimpan.',
              fullPage: false,
              onRetry: () {},
            ),
          ),
        ),
      );

      expect(find.text('Koneksi Terputus / Sinyal Lemah'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(find.text('Muat Ulang'), findsOneWidget);
    });
  });
}
