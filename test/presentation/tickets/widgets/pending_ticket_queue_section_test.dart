import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/providers/connectivity_provider.dart';
import 'package:halo_apu_mobile/core/services/pending_ticket_service.dart';
import 'package:halo_apu_mobile/domain/models/pending_ticket_model.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/pending_ticket_queue_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    PendingTicketService.resetForTest();
    NetworkStatus.resetForTest();
  });

  PendingTicketItem makeItem({
    required String id,
    required PendingTicketStatus status,
    String? error,
    int attachmentCount = 0,
  }) {
    return PendingTicketItem(
      queueId: id,
      ownerKey: 'user:1',
      subUnitId: 4,
      unitName: 'IT Support',
      subUnitName: 'Perbaikan Laptop',
      priority: 'normal',
      formData: const {'1': 'Layar berkedip saat dinyalakan'},
      fieldLabels: const {'1': 'Keluhan'},
      attachments: List.generate(
        attachmentCount,
        (i) => PendingAttachmentEntry(
          fieldKey: '2',
          storedPath: '/tmp/file_$i.pdf',
          originalName: 'file_$i.pdf',
        ),
      ),
      status: status,
      lastError: error,
      createdAt: DateTime(2026, 12, 16, 10, 30),
      updatedAt: DateTime(2026, 12, 16, 10, 30),
    );
  }

  testWidgets(
      'PendingTicketQueueSection displays statuses, attachment counts, error reason, and invokes actions',
      (tester) async {
    final notifier = ConnectivityNotifier();
    PendingTicketItem? retried;
    PendingTicketItem? edited;
    PendingTicketItem? deleted;

    final items = [
      makeItem(
        id: 'q_queued',
        status: PendingTicketStatus.queued,
        attachmentCount: 2,
      ),
      makeItem(
        id: 'q_failed',
        status: PendingTicketStatus.failed,
        error: 'Aset ini sudah dipesan pada jam tersebut.',
      ),
      makeItem(
        id: 'q_syncing',
        status: PendingTicketStatus.syncing,
      ),
    ];
    PendingTicketService.queueNotifier.value = items;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectivityProvider.overrideWith((_) {
            notifier.state = false;
            return notifier;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PendingTicketQueueSection(
                onRetryItem: (item) async => retried = item,
                onEditItem: (item) => edited = item,
                onDeleteItem: (item) async => deleted = item,
                onRetryAll: () async {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Antrean Tiket Offline (3)'), findsOneWidget);
    expect(find.text('Menunggu Jaringan'), findsOneWidget);
    expect(find.text('Perlu Diperbaiki'), findsOneWidget);
    expect(find.text('Sedang Mengirim...'), findsOneWidget);
    expect(find.text('2 lampiran tersimpan di HP'), findsOneWidget);
    expect(find.text('Aset ini sudah dipesan pada jam tersebut.'), findsOneWidget);

    await tester.tap(find.text('Kirim Ulang').first);
    await tester.pump();
    expect(retried?.queueId, 'q_queued');

    await tester.tap(find.text('Edit di Form').first);
    await tester.pump();
    expect(edited?.queueId, 'q_queued');

    await tester.tap(find.byIcon(Icons.delete_outline_rounded).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hapus Tiket Antrean?'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Hapus'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(deleted?.queueId, 'q_queued');
  });
}
