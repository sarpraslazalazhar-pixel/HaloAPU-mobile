import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/domain/models/monitor_asset_model.dart';
import 'package:halo_apu_mobile/domain/models/monitor_calendar_model.dart';
import 'package:halo_apu_mobile/presentation/dashboard/providers/monitor_provider.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/asset_booking_schedule_widget.dart';

class FakeMonitorNotifier extends StateNotifier<MonitorState> implements MonitorNotifier {
  FakeMonitorNotifier(List<MonitorAssetModel> assets, List<MonitorCalendarModel> calendar)
      : super(MonitorState(
          assets: AsyncValue.data(assets),
          calendar: AsyncValue.data(calendar),
        ));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final sampleAssets = [
    MonitorAssetModel(
      namaAset: 'Ruang Rapat Utama',
      tipe: 'Ruangan',
      status: 'Sedang Dipakai',
      user: 'Budi Santoso',
      waktu: '09:00 - 11:00',
    ),
    MonitorAssetModel(
      namaAset: 'Ruang Aula',
      tipe: 'Ruangan',
      status: 'Tersedia',
    ),
    MonitorAssetModel(
      namaAset: 'Toyota Avanza B 1234 CD',
      tipe: 'Kendaraan',
      status: 'Dipesan',
      user: 'Siti Aminah',
      waktu: '13:00 - 15:00',
    ),
  ];

  final futureDt = DateTime.now().add(const Duration(days: 7));
  final futureDate =
      '${futureDt.year}-${futureDt.month.toString().padLeft(2, '0')}-${futureDt.day.toString().padLeft(2, '0')}';

  final sampleCalendar = [
    MonitorCalendarModel(
      date: futureDate,
      bookings: [
        MonitorCalendarItemModel(
          id: 1,
          namaAset: 'Ruang Rapat Utama',
          tipe: 'Ruangan',
          status: 'Sedang Dipakai',
          user: 'Budi Santoso',
          waktu: '09:00 - 11:00',
        ),
      ],
    ),
  ];

  final subUnitSample = {
    'id': 10,
    'nama_layanan': 'Pemesanan Ruang Rapat',
    'is_monitored': true,
    'monitor_kategori': 'Ruangan',
    'monitor_asset_field_id': '101',
    'monitor_date_field_id': '102',
    'monitor_start_field_id': '103',
    'monitor_end_field_id': '104',
  };

  Widget createWidget({
    required Map<String, dynamic> formData,
    void Function(bool hasConflict, String? conflictMessage)? onConflictChanged,
  }) {
    return ProviderScope(
      overrides: [
        monitorProvider.overrideWith((ref) => FakeMonitorNotifier(sampleAssets, sampleCalendar)),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AssetBookingScheduleWidget(
              subUnit: subUnitSample,
              formData: formData,
              onConflictChanged: onConflictChanged,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('Menampilkan prompt jika aset belum dipilih', (tester) async {
    await tester.pumpWidget(createWidget(formData: {}));
    await tester.pumpAndSettle();

    expect(find.textContaining('Pilih Ruangan pada formulir'), findsOneWidget);
    expect(find.text('LIVE MONITOR • RUANGAN'), findsOneWidget);
  });

  testWidgets('Menampilkan banner "Sedang Digunakan" ketika aset yang dipakai dipilih', (tester) async {
    await tester.pumpWidget(createWidget(formData: {
      '101': 'Ruang Rapat Utama',
      '102': futureDate,
    }));
    await tester.pumpAndSettle();

    expect(find.text('SEDANG DIGUNAKAN'), findsOneWidget);
    expect(find.textContaining('Budi Santoso'), findsWidgets);
    expect(find.textContaining('Catatan: Anda tetap bisa memesan untuk jam setelahnya'), findsOneWidget);
  });

  testWidgets('Menampilkan banner "Tersedia" ketika aset kosong dipilih', (tester) async {
    await tester.pumpWidget(createWidget(formData: {
      '101': 'Ruang Aula',
      '102': futureDate,
    }));
    await tester.pumpAndSettle();

    expect(find.text('TERSEDIA'), findsOneWidget);
    expect(find.textContaining('Tidak ada kegiatan berlangsung'), findsOneWidget);
  });

  testWidgets('Mendeteksi bentrok jadwal dan menampilkan peringatan merah', (tester) async {
    bool? conflictDetected;
    String? conflictMsg;

    await tester.pumpWidget(createWidget(
      formData: {
        '101': 'Ruang Rapat Utama',
        '102': futureDate,
        '103': '10:00',
        '104': '12:00', // Bentrok dengan 09:00 - 11:00
      },
      onConflictChanged: (hasConflict, msg) {
        conflictDetected = hasConflict;
        conflictMsg = msg;
      },
    ));
    await tester.pumpAndSettle();

    expect(conflictDetected, isTrue);
    expect(conflictMsg, contains('Jadwal Bentrok'));
    expect(find.text('Jadwal Bentrok!'), findsOneWidget);
    expect(find.textContaining('sudah dipesan pada jam 09:00 - 11:00 oleh Budi Santoso'), findsOneWidget);
  });

  testWidgets('Tidak bentrok ketika jam dipesan di luar jadwal terisi (back-to-back)', (tester) async {
    bool? conflictDetected;

    await tester.pumpWidget(createWidget(
      formData: {
        '101': 'Ruang Rapat Utama',
        '102': futureDate,
        '103': '11:00', // Selesai jam 11:00, mulai jam 11:00 -> Aman!
        '104': '13:00',
      },
      onConflictChanged: (hasConflict, msg) {
        conflictDetected = hasConflict;
      },
    ));
    await tester.pumpAndSettle();

    expect(conflictDetected, isFalse);
    expect(find.text('Jadwal Bentrok!'), findsNothing);
  });

  testWidgets('Menampilkan slot bar dan daftar reservasi terjadwal', (tester) async {
    await tester.pumpWidget(createWidget(formData: {
      '101': 'Ruang Rapat Utama',
      '102': futureDate,
    }));
    await tester.pumpAndSettle();

    // 10 slot jam: 08 s/d 17
    expect(find.text('08'), findsOneWidget);
    expect(find.text('09'), findsOneWidget);
    expect(find.text('17'), findsOneWidget);

    // Keterangan legend
    expect(find.text('Tersedia'), findsOneWidget);
    expect(find.text('Terisi'), findsOneWidget);
    expect(find.text('Pilihan Anda'), findsOneWidget);

    // Daftar reservasi
    expect(find.text('09:00 - 11:00'), findsWidgets);
  });

  testWidgets('Menampilkan booking multi-hari pada hari tengah, mengunci slot bar, dan mendeteksi bentrok 1-hari vs multi-hari', (tester) async {
    final day1 = DateTime.now().add(const Duration(days: 10));
    final day2 = day1.add(const Duration(days: 1));
    final day3 = day1.add(const Duration(days: 2));
    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final multiDayItem = MonitorCalendarItemModel.fromJson({
      'id': 99,
      'nama_aset': 'Innova Putih',
      'tipe': 'Kendaraan',
      'status': 'disetujui',
      'user': 'Ahmad Fauzi',
      'waktu': '27 Dec 08:00 - 29 Dec 17:00',
      'waktu_hari_ini': 'Sepanjang hari',
      'day_start_time': '00:00',
      'day_end_time': '23:59',
      'is_multi_day': true,
      'day_index': 2,
      'total_days': 3,
      'is_full_day': true,
      'waktu_raw': {
        'start': DateTime(day1.year, day1.month, day1.day, 8, 0).toIso8601String(),
        'end': DateTime(day3.year, day3.month, day3.day, 17, 0).toIso8601String(),
      },
    });

    final vehicleSubUnit = {
      'id': 11,
      'nama_layanan': 'Penggunaan Kendaraan',
      'is_monitored': true,
      'monitor_kategori': 'Kendaraan',
      'monitor_asset_field_id': '201',
      'monitor_date_field_id': '202',
      'monitor_end_date_field_id': '203',
      'monitor_start_field_id': '204',
      'monitor_end_field_id': '205',
    };

    bool? conflictDetected;
    String? conflictMsg;

    await tester.pumpWidget(ProviderScope(
      overrides: [
        monitorProvider.overrideWith((ref) => FakeMonitorNotifier(sampleAssets, [
          MonitorCalendarModel(date: fmt(day2), bookings: [multiDayItem]),
        ])),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AssetBookingScheduleWidget(
              subUnit: vehicleSubUnit,
              formData: {
                '201': 'Innova Putih',
                '202': fmt(day2),
                '204': '10:00',
                '205': '12:00',
              },
              onConflictChanged: (hasConflict, msg) {
                conflictDetected = hasConflict;
                conflictMsg = msg;
              },
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(conflictDetected, isTrue);
    expect(conflictMsg, contains('27 Dec 08:00 - 29 Dec 17:00'));
    expect(find.text('Jadwal Bentrok!'), findsOneWidget);
    expect(find.text('Hari 2/3 • Sepanjang hari'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsWidgets);
  });

  testWidgets('Pengajuan multi-hari user (jam selesai < jam mulai) menampilkan rentang hari, deduplikasi daftar, dan deteksi bentrok hari tengah', (tester) async {
    final startDay = DateTime.now().add(const Duration(days: 14));
    final middleDay = startDay.add(const Duration(days: 1));
    final endDay = startDay.add(const Duration(days: 2));
    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final existingBookingDay1 = MonitorCalendarItemModel.fromJson({
      'id': 55,
      'nama_aset': 'Aula Nurhayati',
      'tipe': 'Ruangan',
      'status': 'open',
      'user': 'Siti Aminah',
      'waktu': '11:00 - 14:00',
      'waktu_hari_ini': '11:00 - 14:00',
      'day_start_time': '11:00',
      'day_end_time': '14:00',
      'is_multi_day': false,
      'waktu_raw': {
        'start': DateTime(middleDay.year, middleDay.month, middleDay.day, 11, 0).toIso8601String(),
        'end': DateTime(middleDay.year, middleDay.month, middleDay.day, 14, 0).toIso8601String(),
      },
    });

    final roomMultiSubUnit = {
      'id': 12,
      'nama_layanan': 'Penggunaan Ruangan',
      'is_monitored': true,
      'monitor_kategori': 'Ruangan',
      'monitor_asset_field_id': '301',
      'monitor_date_field_id': '302',
      'monitor_end_date_field_id': '303',
      'monitor_start_field_id': '304',
      'monitor_end_field_id': '305',
    };

    bool? conflictDetected;

    await tester.pumpWidget(ProviderScope(
      overrides: [
        monitorProvider.overrideWith((ref) => FakeMonitorNotifier(sampleAssets, [
          MonitorCalendarModel(date: fmt(middleDay), bookings: [existingBookingDay1]),
        ])),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AssetBookingScheduleWidget(
              subUnit: roomMultiSubUnit,
              formData: {
                '301': 'Aula Nurhayati',
                '302': fmt(startDay),
                '303': fmt(endDay),
                '304': '15:00',
                '305': '09:00', // Valid karena multi-hari (startDay 15:00 -> endDay 09:00)
              },
              onConflictChanged: (hasConflict, msg) {
                conflictDetected = hasConflict;
              },
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(conflictDetected, isTrue);
    expect(find.textContaining('(3 hari)'), findsWidgets);
    expect(find.text('Siti Aminah'), findsOneWidget);
    expect(find.text('Jadwal Bentrok!'), findsOneWidget);
  });
}
