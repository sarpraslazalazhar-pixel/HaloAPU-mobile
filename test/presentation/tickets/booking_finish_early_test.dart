import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/theme/app_theme.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/presentation/tickets/admin_ticket_list_screen.dart';
import 'package:halo_apu_mobile/presentation/tickets/providers/admin_ticket_provider.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/ticket_card.dart';

class _StubAdminTicketNotifier
    extends StateNotifier<AsyncValue<List<TicketModel>>>
    implements AdminTicketNotifier {
  _StubAdminTicketNotifier(
    List<TicketModel> tickets, {
    String currentTab = 'masuk',
    bool isEquipmentLoanManager = true,
    bool isPersonalFacilityTab = false,
  })  : _currentTab = currentTab,
        _isEquipmentLoanManager = isEquipmentLoanManager,
        _isPersonalFacilityTab = isPersonalFacilityTab,
        super(AsyncValue.data(tickets));

  final String _currentTab;
  final bool _isEquipmentLoanManager;
  final bool _isPersonalFacilityTab;

  @override
  bool get hasMore => false;

  @override
  bool get isLoadingMore => false;

  @override
  String get currentTab => _currentTab;

  @override
  bool get canViewEquipmentLoans => true;

  @override
  bool get isEquipmentLoanManager => _isEquipmentLoanManager;

  @override
  bool get isPersonalFacilityTab => _isPersonalFacilityTab;

  @override
  int get peminjamanAlatCount => 0;

  @override
  int get myPendingReturnCount => 0;

  @override
  String get loanStage => 'aktif';

  @override
  Map<String, int> get loanStageCounts => const {};

  @override
  void setTab(String tab) {}

  @override
  void setLoanStage(String stage) {}

  @override
  void setFilter(String filter) {}

  @override
  void setSearchQuery(String query) {}

  @override
  Future<void> loadMore() async {}

  @override
  Future<void> refresh() async {}

  @override
  void updateTicket(TicketModel updatedTicket) {}
}

TicketModel _makeRoomBookingTicket({
  String id = '2026-101',
  String title = 'Peminjaman Ruangan Meeting',
  String category = 'Peminjaman Ruangan',
  String bookingStatusLabel = 'Sedang Dipakai',
  bool canFinishEarly = true,
  bool isEquipmentLoan = false,
}) {
  return TicketModel.safeFromJson({
    'id': id,
    'title': title,
    'category': category,
    'status': 'on_proses',
    'createdAt': '2026-12-03T08:00:00Z',
    'requesterName': 'Budi Pemohon',
    'assignedTo': 'Admin Ditugaskan',
    'description': jsonEncode({
      'Ruangan': 'Ruang Rapat A',
      'Keperluan': 'Rapat Koordinasi',
    }),
    'wajib_kembali': false,
    'is_equipment_loan': isEquipmentLoan,
    'has_booking': true,
    'booking_id': 55,
    'booking_nama_aset': 'Ruang Rapat A',
    'booking_tipe': 'Ruangan',
    'booking_status': canFinishEarly ? 'on_proses' : 'selesai',
    'booking_status_label': bookingStatusLabel,
    'booking_waktu': '03 Des 2026, 09:00 - 12:00',
    'can_finish_booking_early': canFinishEarly,
  });
}

void main() {
  testWidgets(
    'TicketCard shows booking summary and Selesaikan Ruangan button for Peminjaman Ruangan',
    (tester) async {
      var quickFinishTapped = false;
      final ticket = _makeRoomBookingTicket();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: TicketCard(
                ticket: ticket,
                showFacilityDetails: true,
                onQuickFinishBooking: () => quickFinishTapped = true,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Ruang Rapat A'), findsNWidgets(2));
      expect(find.text('03 Des 2026, 09:00 - 12:00'), findsOneWidget);
      expect(find.text('Sedang Dipakai'), findsOneWidget);
      expect(find.text('Selesaikan Ruangan'), findsOneWidget);
      expect(find.text('Menunggu Persetujuan'), findsNothing);

      await tester.tap(find.text('Selesaikan Ruangan'));
      expect(quickFinishTapped, isTrue);
    },
  );

  testWidgets(
    'TicketCard hides Selesaikan Ruangan button when booking is already finished',
    (tester) async {
      final ticket = _makeRoomBookingTicket(
        bookingStatusLabel: 'Selesai Digunakan',
        canFinishEarly: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: TicketCard(
                ticket: ticket,
                showFacilityDetails: true,
                onQuickFinishBooking: null,
                onTap: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Ruang Rapat A'), findsNWidgets(2));
      expect(find.text('03 Des 2026, 09:00 - 12:00'), findsOneWidget);
      expect(find.text('Selesai Digunakan'), findsOneWidget);
      expect(find.text('Selesaikan Ruangan'), findsNothing);
    },
  );

  testWidgets(
    'AdminTicketListScreen displays Selesaikan Ruangan quick button and opens confirm dialog',
    (tester) async {
      final ticket = _makeRoomBookingTicket();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminTicketProvider.overrideWith(
              (ref) => _StubAdminTicketNotifier([ticket]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AdminTicketListScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Peminjaman Ruangan Meeting'), findsOneWidget);
      expect(find.text('Ruang Rapat A'), findsNWidgets(2));
      expect(find.text('03 Des 2026, 09:00 - 12:00'), findsOneWidget);
      expect(find.text('Sedang Dipakai'), findsOneWidget);
      expect(find.text('Selesaikan Ruangan'), findsOneWidget);
      expect(find.text('Menunggu Persetujuan'), findsNothing);

      await tester.tap(find.text('Selesaikan Ruangan'));
      await tester.pumpAndSettle();

      expect(find.text('Selesaikan Ruangan?'), findsOneWidget);
      expect(find.text('Ya, Selesaikan'), findsOneWidget);
    },
  );

  testWidgets(
    'AdminTicketListScreen shows Pinjam & Fasilitas tab and room booking card when isPersonalFacilityTab is true',
    (tester) async {
      final roomTicket = _makeRoomBookingTicket(
        id: '2026-202',
        title: 'Peminjaman Ruangan VIP',
      );
      final loanTicket = TicketModel.safeFromJson({
        'id': '2026-203',
        'title': 'Peminjaman Proyektor',
        'category': 'Peminjaman Alat',
        'status': 'solve',
        'createdAt': '2026-12-03T08:00:00Z',
        'requesterName': 'IT Operator',
        'wajib_kembali': true,
        'is_equipment_loan': true,
        'status_peminjaman': 'Sedang Dipinjam',
        'alat_text': 'Infokus',
        'rentang_waktu': '03 Des 2026',
        'diserahkan_at': '03 Des 2026, 09:00',
        'can_lapor_kembali': true,
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminTicketProvider.overrideWith(
              (ref) => _StubAdminTicketNotifier(
                [roomTicket, loanTicket],
                currentTab: 'peminjaman_alat',
                isEquipmentLoanManager: false,
                isPersonalFacilityTab: true,
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AdminTicketListScreen(initialTab: 'peminjaman_alat'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Pinjam & Fasilitas'), findsOneWidget);
      expect(find.text('Pinjam Alat'), findsNothing);
      expect(find.text('Ruang Rapat A'), findsNWidgets(2));
      expect(find.text('Sedang Dipakai'), findsOneWidget);
      expect(find.text('Selesaikan Ruangan'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Lapor Kembalikan Alat'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Lapor Kembalikan Alat'), findsOneWidget);
    },
  );
}
