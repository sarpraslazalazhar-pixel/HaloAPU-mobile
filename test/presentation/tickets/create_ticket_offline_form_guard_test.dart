import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/cache_service.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/core/services/ticket_service.dart';
import 'package:halo_apu_mobile/core/storage/secure_storage_helper.dart';
import 'package:halo_apu_mobile/presentation/tickets/create_ticket_screen.dart';
import 'package:hive/hive.dart';

class _InMemorySecureStorage extends FlutterSecureStorage {
  final Map<String, String> store = {};

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      store[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      store.remove(key);
    } else {
      store[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    store.remove(key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    store.clear();
  }
}

class _ScriptedAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _ScriptedAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory hiveDir;
  late Directory supportDir;
  late _InMemorySecureStorage fakeStorage;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('haloapu_create_guard_hive_');
    supportDir =
        await Directory.systemTemp.createTemp('haloapu_create_guard_support_');
    Hive.init(hiveDir.path);
    await Hive.openBox(PendingTicketService.boxName);
    await CacheService.init();
  });

  setUp(() async {
    fakeStorage = _InMemorySecureStorage();
    fakeStorage.store['auth_token'] = 'test-token';
    fakeStorage.store['user_role'] = 'user';
    fakeStorage.store['user_data'] = jsonEncode({'id': 1, 'name': 'User Uji'});
    SafeSecureStorage.setStorageForTesting(fakeStorage);
    NetworkStatus.resetForTest();
    PendingTicketService.resetForTest();
    await CacheService.clear();
    await Hive.box(PendingTicketService.boxName).clear();
    PendingTicketService.setTestOverrides(
      storageDirProvider: () async => supportDir,
      ownerKeyProvider: () async => 'user:1',
      activeOwnerKey: 'user:1',
    );
  });

  tearDown(() {
    SafeSecureStorage.clearMemoryCacheForTesting();
    NetworkStatus.resetForTest();
    PendingTicketService.resetForTest();
  });

  tearDownAll(() async {
    try {
      await Future.any<void>([
        Hive.close(),
        Future<void>.delayed(const Duration(seconds: 2)),
      ]);
    } catch (_) {}
    for (final dir in [hiveDir, supportDir]) {
      try {
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      } catch (_) {}
    }
  });

  TicketService buildOfflineFailingService() {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    dio.httpClientAdapter = _ScriptedAdapter((options) async {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });
    return TicketService(dio: dio);
  }

  Future<void> pumpTransition(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }

  testWidgets(
      'blocks advancing or submitting offline when service form schema has never been cached',
      timeout: const Timeout(Duration(seconds: 20)),
      (tester) async {
    // Hanya services_catalog tanpa form_fields yang tersimpan
    await tester.runAsync(() async {
      await CacheService.put(
        CacheService.servicesKey(),
        [
          {
            'id': 1,
            'nama_unit': 'IT Support',
            'deskripsi': 'Unit IT',
            'sub_units': [
              {
                'id': 99,
                'nama_layanan': 'Install Software',
                'deskripsi': 'Permintaan instalasi',
                'is_monitored': false,
              },
            ],
          },
        ],
        ttlSeconds: 3600,
      );
    });

    final connectivityNotifier = ConnectivityNotifier.forTest(initialOnline: false);
    NetworkStatus.setConnectivityOnline(false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((_) {
            connectivityNotifier.state = false;
            return connectivityNotifier;
          }),
        ],
        child: MaterialApp(
          home: CreateTicketScreen(
            ticketService: buildOfflineFailingService(),
          ),
        ),
      ),
    );
    await pumpTransition(tester);

    // Pilih Unit & SubUnit di Step 0
    await tester.tap(find.text('IT Support'));
    await pumpTransition(tester);

    expect(
      find.text('Butuh internet untuk mengunduh form pertama kali'),
      findsOneWidget,
    );

    await tester.tap(find.text('Install Software'));
    await pumpTransition(tester);

    // Lanjut ke Step 1 (Isi Detail)
    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);

    // Tampilkan pesan form offline & tombol terkunci mati
    expect(
      find.text('Formulir layanan ini belum tersimpan untuk mode offline'),
      findsOneWidget,
    );
    expect(find.text('Formulir Belum Tersedia'), findsOneWidget);

    final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
    expect(button.onPressed, isNull);

    // Tap tombol terkunci tidak memindahkan step & tidak membuat antrean kosong
    await tester.tap(find.text('Formulir Belum Tersedia'), warnIfMissed: false);
    await pumpTransition(tester);

    expect(find.text('Isi Detail'), findsOneWidget);
    expect(find.text('Ulasan & Kirim'), findsNothing);
    expect(PendingTicketService.queueNotifier.value, isEmpty);
  });

  testWidgets(
      'auto-populates form fields from bundled /services cache offline and enforces required validation before enqueueing',
      timeout: const Timeout(Duration(seconds: 20)),
      (tester) async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    var onlineServerAvailable = true;
    dio.httpClientAdapter = _ScriptedAdapter((options) async {
      if (!onlineServerAvailable) {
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
                'nama_unit': 'Umum',
                'deskripsi': 'Layanan Umum',
                'sub_units': [
                  {
                    'id': 42,
                    'nama_layanan': 'Perbaikan AC',
                    'deskripsi': 'Servis AC ruangan',
                    'is_monitored': false,
                    'form_fields': [
                      {
                        'id': 501,
                        'label': 'Judul Permintaan',
                        'tipe_field': 'teks_pendek',
                        'wajib': true,
                        'urutan': 1,
                      },
                      {
                        'id': 502,
                        'label': 'Setuju Syarat',
                        'tipe_field': 'checkbox',
                        'wajib': true,
                        'urutan': 2,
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
      }
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });

    final ticketService = TicketService(dio: dio);
    // Simulasikan saat buka Dasbor / setelah login online (belum pernah buka Buat Tiket)
    final servicesRes = await tester.runAsync(() => ticketService.getServices());
    expect(servicesRes?['success'], isTrue);

    // Sekarang perangkat masuk mode offline total
    onlineServerAvailable = false;
    final connectivityNotifier = ConnectivityNotifier.forTest(initialOnline: false);
    NetworkStatus.setConnectivityOnline(false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((_) {
            connectivityNotifier.state = false;
            return connectivityNotifier;
          }),
        ],
        child: MaterialApp(
          home: CreateTicketScreen(
            ticketService: ticketService,
          ),
        ),
      ),
    );
    await pumpTransition(tester);

    // Pilih Unit & SubUnit saat offline
    await tester.tap(find.text('Umum'));
    await pumpTransition(tester);
    expect(
      find.text('Butuh internet untuk mengunduh form pertama kali'),
      findsNothing,
    );
    await tester.tap(find.text('Perbaikan AC'));
    await pumpTransition(tester);

    // Lanjut ke Step 1 -> Form langsung muncul tanpa harus buka Buat Tiket saat online
    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);

    expect(find.text('Judul Permintaan'), findsOneWidget);
    expect(find.text('Ya, setuju syarat'), findsOneWidget);

    // Coba lanjut dengan field wajib kosong -> tetap diblokir
    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);
    expect(find.text('Judul Permintaan wajib diisi!'), findsOneWidget);
    expect(find.text('Isi Detail'), findsOneWidget);

    // Isi teks wajib & belum centang checkbox wajib -> tetap diblokir
    await tester.enterText(find.byType(TextFormField).first, 'AC Ruang 201 bocor');
    await tester.pump();
    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);
    expect(find.text('Setuju Syarat wajib diisi!'), findsOneWidget);

    // Centang checkbox wajib -> lolos Step 2 -> Step 3 (Lampiran) -> Step 4 (Review)
    await tester.tap(find.byType(Checkbox));
    await pumpTransition(tester);
    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);
    expect(find.text('Lampiran'), findsOneWidget);

    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);
    expect(find.text('Ulasan & Kirim'), findsOneWidget);

    // Kirim tiket saat offline -> masuk antrean lokal DENGAN formData terisi
    await tester.tap(find.text('Kirim Tiket'));
    await tester.pump();
    for (var i = 0; i < 40 && PendingTicketService.queueNotifier.value.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await tester.pump();
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Tiket Tersimpan di HP'), findsOneWidget);
    expect(PendingTicketService.queueNotifier.value.length, 1);
    final queued = PendingTicketService.queueNotifier.value.single;
    expect(queued.subUnitId, 42);
    expect(queued.formData['501'], 'AC Ruang 201 bocor');
    expect(queued.formData['502'], isTrue);
  });
}
