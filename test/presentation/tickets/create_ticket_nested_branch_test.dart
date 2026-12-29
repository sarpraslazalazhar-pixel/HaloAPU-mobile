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
import 'package:halo_apu_mobile/presentation/tickets/widgets/ticket_edit_form_sheet.dart';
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
    hiveDir = await Directory.systemTemp.createTemp('haloapu_nested_hive_');
    supportDir = await Directory.systemTemp.createTemp('haloapu_nested_support_');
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

  Future<void> pumpTransition(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }

  TicketService buildNestedService() {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
    final sub13Fields = [
      {
        'id': 62,
        'sub_unit_id': 13,
        'label': 'Jenis Bantuan',
        'tipe_field': 'dropdown',
        'wajib': true,
        'opsi': ['Hardware', 'Software'],
        'parent_field_id': null,
        'trigger_value': null,
        'urutan': 1,
      },
      {
        'id': 63,
        'sub_unit_id': 13,
        'label': 'Hardware',
        'tipe_field': 'dropdown',
        'wajib': true,
        'opsi': ['Laptop', 'Printer', 'Lainnya'],
        'parent_field_id': 62,
        'trigger_value': 'Hardware',
        'urutan': 2,
      },
      {
        'id': 64,
        'sub_unit_id': 13,
        'label': 'Software',
        'tipe_field': 'dropdown',
        'wajib': true,
        'opsi': ['Office', 'Lainnya'],
        'parent_field_id': 62,
        'trigger_value': 'Software',
        'urutan': 3,
      },
      {
        'id': 95,
        'sub_unit_id': 13,
        'label': 'Keterangan Tambahan',
        'tipe_field': 'teks_panjang',
        'wajib': false,
        'opsi': [],
        'parent_field_id': null,
        'trigger_value': null,
        'urutan': 4,
      },
      {
        'id': 132,
        'sub_unit_id': 13,
        'label': 'Lainnya',
        'tipe_field': 'teks_pendek',
        'wajib': true,
        'opsi': [],
        'parent_field_id': 63,
        'trigger_value': 'Lainnya',
        'urutan': 5,
      },
    ];
    final sub27Fields = [
      {
        'id': 155,
        'sub_unit_id': 27,
        'label': 'Keperluan',
        'tipe_field': 'dropdown',
        'wajib': true,
        'opsi': ['Buat Sistem Aplikasi', 'Kendala Sistem Aplikasi'],
        'parent_field_id': null,
        'trigger_value': null,
        'urutan': 1,
      },
      {
        'id': 129,
        'sub_unit_id': 27,
        'label': 'Nama Sistem Aplikasi',
        'tipe_field': 'dropdown',
        'wajib': true,
        'opsi': ['HaloAPU', 'Amana', 'Lainnya'],
        'parent_field_id': 155,
        'trigger_value': 'Kendala Sistem Aplikasi',
        'urutan': 2,
      },
      {
        'id': 130,
        'sub_unit_id': 27,
        'label': 'Deskripsi',
        'tipe_field': 'teks_panjang',
        'wajib': true,
        'opsi': [],
        'parent_field_id': null,
        'trigger_value': null,
        'urutan': 3,
      },
      {
        'id': 147,
        'sub_unit_id': 27,
        'label': 'Nama Sistem/aplikasi',
        'tipe_field': 'teks_pendek',
        'wajib': true,
        'opsi': [],
        'parent_field_id': 129,
        'trigger_value': 'Lainnya',
        'urutan': 5,
      },
    ];
    dio.httpClientAdapter = _ScriptedAdapter((options) async {
      if (options.path == '/services') {
        return ResponseBody.fromString(
          jsonEncode({
            'data': [
              {
                'id': 2,
                'nama_unit': 'IT',
                'deskripsi': 'Unit IT',
                'sub_units': [
                  {
                    'id': 13,
                    'nama_layanan': 'Maintenance Hardware & Software',
                    'deskripsi': 'Maintenance',
                    'is_monitored': false,
                    'form_fields': sub13Fields,
                  },
                  {
                    'id': 27,
                    'nama_layanan': 'Sistem Aplikasi',
                    'deskripsi': 'Kendala & pengembangan aplikasi',
                    'is_monitored': false,
                    'form_fields': sub27Fields,
                  },
                ],
              },
            ],
          }),
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      }
      if (options.path == '/services/13/fields') {
        return ResponseBody.fromString(
          jsonEncode({'data': sub13Fields}),
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      }
      if (options.path == '/services/27/fields') {
        return ResponseBody.fromString(
          jsonEncode({'data': sub27Fields}),
          200,
          headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
        );
      }
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });
    return TicketService(dio: dio);
  }

  testWidgets('renders grandchild field in CreateTicketScreen for sub_unit 13 and 27',
      timeout: const Timeout(Duration(seconds: 20)),
      (tester) async {
    final svc = buildNestedService();
    await tester.runAsync(() => svc.getServices());
    final connectivityNotifier = ConnectivityNotifier.forTest(initialOnline: true);
    NetworkStatus.setConnectivityOnline(true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((_) {
            connectivityNotifier.state = true;
            return connectivityNotifier;
          }),
        ],
        child: MaterialApp(home: CreateTicketScreen(ticketService: svc)),
      ),
    );
    await pumpTransition(tester);

    await tester.tap(find.text('IT'));
    await pumpTransition(tester);
    await tester.tap(find.text('Maintenance Hardware & Software'));
    await pumpTransition(tester);
    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);

    expect(find.text('Jenis Bantuan'), findsOneWidget);
    expect(find.byKey(const ValueKey('field_63')), findsNothing);
    expect(find.byKey(const ValueKey('field_132')), findsNothing);

    // Pilih Jenis Bantuan -> Hardware
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await pumpTransition(tester);
    await tester.tap(find.text('Hardware').last);
    await pumpTransition(tester);

    expect(find.byKey(const ValueKey('field_63')), findsOneWidget);
    expect(find.byKey(const ValueKey('field_132')), findsNothing);

    // Pilih Hardware -> Lainnya
    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await pumpTransition(tester);
    await tester.tap(find.text('Lainnya').last);
    await pumpTransition(tester);

    expect(find.byKey(const ValueKey('field_132')), findsOneWidget);

    // Ganti Jenis Bantuan -> Software -> child 63 dan grandchild 132 harus sembunyi
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await pumpTransition(tester);
    await tester.tap(find.text('Software').last);
    await pumpTransition(tester);

    expect(find.byKey(const ValueKey('field_63')), findsNothing);
    expect(find.byKey(const ValueKey('field_132')), findsNothing);
    expect(find.byKey(const ValueKey('field_64')), findsOneWidget);

    // Kembali ke Step 0, pilih sub_unit 27 (Sistem Aplikasi)
    await tester.tap(find.byIcon(Icons.arrow_back));
    await pumpTransition(tester);
    await tester.tap(find.text('Sistem Aplikasi'));
    await pumpTransition(tester);
    await tester.tap(find.text('Langkah Selanjutnya'));
    await pumpTransition(tester);

    expect(find.byKey(const ValueKey('field_155')), findsOneWidget);
    expect(find.byKey(const ValueKey('field_129')), findsNothing);
    expect(find.byKey(const ValueKey('field_147')), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await pumpTransition(tester);
    await tester.tap(find.text('Kendala Sistem Aplikasi').last);
    await pumpTransition(tester);
    expect(find.byKey(const ValueKey('field_129')), findsOneWidget);
    expect(find.byKey(const ValueKey('field_147')), findsNothing);

    await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
    await pumpTransition(tester);
    await tester.tap(find.text('Lainnya').last);
    await pumpTransition(tester);
    expect(find.byKey(const ValueKey('field_147')), findsOneWidget);

    // Ganti Keperluan -> Buat Sistem Aplikasi -> child 129 dan grandchild 147 harus sembunyi
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await pumpTransition(tester);
    await tester.tap(find.text('Buat Sistem Aplikasi').last);
    await pumpTransition(tester);
    expect(find.byKey(const ValueKey('field_129')), findsNothing);
    expect(find.byKey(const ValueKey('field_147')), findsNothing);
  });

  testWidgets('renders grandchild field in TicketEditFormSheet with camelCase parentFieldId',
      timeout: const Timeout(Duration(seconds: 20)),
      (tester) async {
    final fields = <Map<String, dynamic>>[
      {
        'id': 155,
        'label': 'Keperluan',
        'type': 'dropdown',
        'required': true,
        'options': ['Buat Sistem Aplikasi', 'Kendala Sistem Aplikasi'],
        'parentFieldId': null,
        'triggerValue': null,
      },
      {
        'id': 129,
        'label': 'Nama Sistem Aplikasi',
        'type': 'dropdown',
        'required': true,
        'options': ['HaloAPU', 'Lainnya'],
        'parentFieldId': 155,
        'triggerValue': 'Kendala Sistem Aplikasi',
      },
      {
        'id': 147,
        'label': 'Nama Sistem/aplikasi',
        'type': 'teks_pendek',
        'required': true,
        'options': [],
        'parentFieldId': 129,
        'triggerValue': 'Lainnya',
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TicketEditFormSheet(
            ticketId: '123456789',
            initialFormData: const {'155': 'Kendala Sistem Aplikasi', '129': 'Lainnya'},
            formFields: fields,
          ),
        ),
      ),
    );
    await pumpTransition(tester);

    expect(find.text('Nama Sistem/aplikasi'), findsOneWidget);
  });
}
