import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/domain/models/monitor_asset_model.dart';
import 'package:halo_apu_mobile/domain/models/monitor_calendar_model.dart';
import 'package:halo_apu_mobile/presentation/dashboard/monitor_screen.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/monitor_provider.dart';

class _FakeMonitorNotifier extends StateNotifier<MonitorState>
    implements MonitorNotifier {
  _FakeMonitorNotifier(
    List<MonitorAssetModel> assets,
    List<MonitorCalendarModel> calendar,
  ) : super(MonitorState(
          assets: AsyncValue.data(assets),
          calendar: AsyncValue.data(calendar),
        ));

  @override
  Future<void> refresh() async {}

  @override
  Future<void> loadData({bool forceRefresh = false}) async {}
}

class _FakeConnectivityNotifier extends StateNotifier<bool>
    implements ConnectivityNotifier {
  _FakeConnectivityNotifier() : super(true);

  @override
  Future<bool> checkNow() async => true;
}

void main() {
  testWidgets(
      'Jadwal Reservasi menampilkan kendaraan dan ruangan berhari-hari di seluruh tanggal aktif tanpa overflow',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final errors = <String>[];
    final originalOnError = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d.toString());

    final sampleAssets = [
      MonitorAssetModel(
        namaAset: 'Innova Putih',
        tipe: 'Kendaraan',
        status: 'Dipesan',
        user: 'Budi Santoso',
        waktu: '17 Dec, 08:00 - 19 Dec, 17:00',
      ),
    ];

    final day1Vehicle = MonitorCalendarItemModel.fromJson({
      'id': 1,
      'nama_aset': 'Innova Putih',
      'tipe': 'Kendaraan',
      'status': 'on_proses',
      'user': 'Budi Santoso',
      'waktu': '17 Dec 08:00 - 19 Dec 17:00',
      'waktu_hari_ini': '08:00 - 23:59',
      'day_start_time': '08:00',
      'day_end_time': '23:59',
      'is_multi_day': true,
      'day_index': 1,
      'total_days': 3,
      'is_full_day': false,
      'waktu_raw': {
        'start': '2026-12-17T08:00:00+07:00',
        'end': '2026-12-19T17:00:00+07:00',
      },
    });
    final day2Vehicle = MonitorCalendarItemModel.fromJson({
      'id': 1,
      'nama_aset': 'Innova Putih',
      'tipe': 'Kendaraan',
      'status': 'on_proses',
      'user': 'Budi Santoso',
      'waktu': '17 Dec 08:00 - 19 Dec 17:00',
      'waktu_hari_ini': 'Sepanjang hari',
      'day_start_time': '00:00',
      'day_end_time': '23:59',
      'is_multi_day': true,
      'day_index': 2,
      'total_days': 3,
      'is_full_day': true,
      'waktu_raw': {
        'start': '2026-12-17T08:00:00+07:00',
        'end': '2026-12-19T17:00:00+07:00',
      },
    });
    final day3Vehicle = MonitorCalendarItemModel.fromJson({
      'id': 1,
      'nama_aset': 'Innova Putih',
      'tipe': 'Kendaraan',
      'status': 'on_proses',
      'user': 'Budi Santoso',
      'waktu': '17 Dec 08:00 - 19 Dec 17:00',
      'waktu_hari_ini': '00:00 - 17:00',
      'day_start_time': '00:00',
      'day_end_time': '17:00',
      'is_multi_day': true,
      'day_index': 3,
      'total_days': 3,
      'is_full_day': false,
      'waktu_raw': {
        'start': '2026-12-17T08:00:00+07:00',
        'end': '2026-12-19T17:00:00+07:00',
      },
    });

    final day2Room = MonitorCalendarItemModel.fromJson({
      'id': 2,
      'nama_aset': 'Aula Nurhayati',
      'tipe': 'Ruangan',
      'status': 'open',
      'user': 'Sari Dewi',
      'waktu': '18 Dec 09:00 - 19 Dec 15:00',
      'waktu_hari_ini': '09:00 - 23:59',
      'day_start_time': '09:00',
      'day_end_time': '23:59',
      'is_multi_day': true,
      'day_index': 1,
      'total_days': 2,
      'is_full_day': false,
      'waktu_raw': {
        'start': '2026-12-18T09:00:00+07:00',
        'end': '2026-12-19T15:00:00+07:00',
      },
    });

    final calendarData = [
      MonitorCalendarModel(date: '2026-12-17', bookings: [day1Vehicle]),
      MonitorCalendarModel(date: '2026-12-18', bookings: [day2Vehicle, day2Room]),
      MonitorCalendarModel(date: '2026-12-19', bookings: [day3Vehicle]),
    ];

    try {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((ref) => _FakeConnectivityNotifier()),
          monitorProvider.overrideWith(
            (ref) => _FakeMonitorNotifier(sampleAssets, calendarData),
          ),
        ],
        child: const MaterialApp(
          home: MonitorScreen(),
        ),
      ));
      await tester.pump(const Duration(seconds: 2));

      // Pindah ke tab Jadwal Reservasi
      await tester.tap(find.text('Jadwal Reservasi'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('17 Des 2026'), findsOneWidget);
      expect(find.text('18 Des 2026'), findsOneWidget);
      expect(find.text('Hari 1/3 • 08:00 - 23:59'), findsOneWidget);
      expect(find.text('Hari 2/3 • Sepanjang hari'), findsOneWidget);
      expect(find.text('Hari 1/2 • 09:00 - 23:59'), findsOneWidget);
      expect(find.text('Aula Nurhayati'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Hari 3/3 • 00:00 - 17:00'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(seconds: 1));
    } finally {
      FlutterError.onError = originalOnError;
    }

    expect(errors, isEmpty, reason: errors.join('\n---\n'));
    expect(find.text('19 Des 2026'), findsOneWidget);
    expect(find.text('Hari 3/3 • 00:00 - 17:00'), findsOneWidget);
    expect(find.text('Innova Putih'), findsWidgets);
    expect(find.text('DISETUJUI'), findsWidgets);
  });
}
