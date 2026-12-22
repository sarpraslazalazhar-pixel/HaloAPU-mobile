import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_area_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_log_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_schedule_model.dart';
import 'package:halo_apu_mobile/domain/models/cleaning/cleaning_task_model.dart';
import 'package:halo_apu_mobile/presentation/cleaning/cleaning_checklist_screen.dart';
import 'package:halo_apu_mobile/presentation/cleaning/cleaning_room_info_sheet.dart';

void main() {
  testWidgets('CleaningRoomInfoSheet renders readonly info without submit action',
      (tester) async {
    const result = CleaningScanResult(
      mode: 'readonly',
      canSubmit: false,
      area: CleaningAreaModel(
        id: 1,
        name: 'Ruang Rapat A',
        fullName: 'Gedung Utama › Ruang Rapat A',
        parentName: 'Gedung Utama',
        code: 'RRA-01',
        floorOrBuilding: 'Lantai 2',
        description: 'Kapasitas 16 orang.',
      ),
      lastCleaning: CleaningLogModel(
        id: 9,
        status: 'completed_on_time',
        obName: 'Andi',
        scannedAt: '2026-12-22 07:00:00',
        completedAt: '2026-12-22 07:10:00',
        durationSeconds: 600,
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CleaningRoomInfoSheet(result: result),
        ),
      ),
    );

    expect(find.text('Ruang Rapat A'), findsOneWidget);
    expect(find.text('Kapasitas 16 orang.'), findsOneWidget);
    expect(find.text('Andi'), findsOneWidget);
    expect(find.text('Tepat Waktu'), findsOneWidget);
    expect(find.text('Selesai & Kirim'), findsNothing);
    expect(find.text('Ambil Foto dari Kamera'), findsNothing);
  });

  testWidgets('CleaningChecklistScreen allows 0 photos and shows max quota',
      (tester) async {
    const scanResult = CleaningScanResult(
      mode: 'checklist',
      canSubmit: true,
      area: CleaningAreaModel(
        id: 1,
        name: 'Pantry',
        fullName: 'Pantry',
      ),
      selectedSchedule: CleaningScheduleModel(
        id: 10,
        title: 'Shift Pagi',
        frequency: 'daily',
        startTime: '06:00:00',
        deadlineTime: '09:00:00',
        maxPhotos: 2,
        status: 'in_progress',
        tasks: [
          CleaningTaskModel(id: 1, name: 'Menyapu'),
          CleaningTaskModel(id: 2, name: 'Mengepel'),
        ],
      ),
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: CleaningChecklistScreen(scanResult: scanResult),
        ),
      ),
    );

    expect(find.text('Menyapu'), findsOneWidget);
    expect(find.text('Mengepel'), findsOneWidget);
    expect(find.text('0 / 2 maks'), findsOneWidget);
    expect(find.text('Ambil Foto dari Kamera'), findsOneWidget);
    expect(find.text('Selesai & Kirim'), findsOneWidget);

    // Pastikan tombol kamera aktif (bisa dipakai) saat 0 foto.
    final cameraBtn = tester.widget<OutlinedButton>(
      find.byKey(const Key('cleaning-camera-button')),
    );
    expect(cameraBtn.onPressed, isNotNull);
  });
}
