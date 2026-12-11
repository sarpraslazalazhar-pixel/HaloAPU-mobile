import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/core/config/app_flavor.dart';
import 'package:halo_apu_mobile/domain/models/monitor_asset_model.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/booking_action_card.dart';

TicketModel _makeBookingTicket({
  String id = '2026-201',
  String bookingStatus = 'on_proses',
  String bookingStatusLabel = 'Dipesan',
  String? confirmationStatus,
  String? confirmationLabel,
  String? confirmationNote,
  String? confirmedBy,
  String? confirmedAt,
  bool canConfirmUse = false,
  bool canConfirmCancel = false,
  bool canFinishEarly = false,
  bool isEquipmentLoan = false,
}) {
  return TicketModel.safeFromJson({
    'id': id,
    'title': 'Peminjaman Kendaraan Innova',
    'category': 'Penggunaan Kendaraan',
    'status': bookingStatus,
    'createdAt': '2026-12-11T07:00:00Z',
    'requesterName': 'Siti Pemohon',
    'is_equipment_loan': isEquipmentLoan,
    'has_booking': true,
    'booking_id': 91,
    'booking_nama_aset': 'Innova Silver',
    'booking_tipe': 'Kendaraan',
    'booking_status': bookingStatus,
    'booking_status_label': bookingStatusLabel,
    'booking_waktu': '11 Des 2026, 09:00 - 12:00',
    'can_finish_booking_early': canFinishEarly,
    'booking_user_confirmation_status': confirmationStatus,
    'booking_user_confirmation_label': confirmationLabel,
    'booking_user_confirmation_note': confirmationNote,
    'booking_user_confirmed_by': confirmedBy,
    'booking_user_confirmed_at': confirmedAt,
    'can_confirm_booking_use': canConfirmUse,
    'can_confirm_booking_cancel': canConfirmCancel,
    'description': {
      'Pilih Kendaraan': 'Innova Silver',
    },
  });
}

void main() {
  group('App Version 1.1.0', () {
    test('FlavorConfig default appVersion is 1.1.0', () {
      expect(FlavorConfig.appVersion, '1.1.0');
    });
  });

  group('Booking user confirmation model parsing', () {
    test('TicketModel parses confirmation fields without leaking to summaryItems', () {
      final ticket = _makeBookingTicket(
        confirmationStatus: 'confirmed_use',
        confirmationLabel: 'Terkonfirmasi Dipakai',
        confirmationNote: 'Unit sudah dipakai ke kantor cabang',
        confirmedBy: 'Siti Pemohon',
        confirmedAt: '2026-12-11T08:45:00+07:00',
        canConfirmUse: true,
        canConfirmCancel: true,
      );

      expect(ticket.bookingUserConfirmationStatus, 'confirmed_use');
      expect(ticket.bookingUserConfirmationLabel, 'Terkonfirmasi Dipakai');
      expect(
        ticket.bookingUserConfirmationNote,
        'Unit sudah dipakai ke kantor cabang',
      );
      expect(ticket.bookingUserConfirmedBy, 'Siti Pemohon');
      expect(ticket.canConfirmBookingUse, isTrue);
      expect(ticket.canConfirmBookingCancel, isTrue);

      final summaryKeys =
          ticket.summaryItems.map((item) => item.key.toLowerCase()).toList();
      expect(summaryKeys, isNot(contains('can_confirm_booking_use')));
      expect(summaryKeys, isNot(contains('can_confirm_booking_cancel')));
      expect(
        summaryKeys.any((k) => k.startsWith('booking_')),
        isFalse,
      );
    });

    test('MonitorAssetModel parses confirmation status, label, and note', () {
      final asset = MonitorAssetModel.fromJson({
        'nama_aset': 'Ruang Meeting Utama',
        'tipe': 'Ruangan',
        'status': 'Dipesan',
        'user': 'Siti Pemohon',
        'waktu': '11 Des 2026, 09:00 - 12:00',
        'booking_id': 12,
        'ticket_id': 20260201,
        'can_finish_early': false,
        'user_confirmation_status': 'confirmed_cancel',
        'user_confirmation_label': 'Info Batal dari User',
        'user_confirmation_note': 'Agenda diundur',
      });

      expect(asset.userConfirmationStatus, 'confirmed_cancel');
      expect(asset.userConfirmationLabel, 'Info Batal dari User');
      expect(asset.userConfirmationNote, 'Agenda diundur');
    });
  });

  group('BookingActionCard widget', () {
    testWidgets(
      'requester can open Info Pembatalan dialog and submit optional note',
      (tester) async {
        String? sentType;
        String? sentNote;

        final ticket = _makeBookingTicket(
          canConfirmUse: true,
          canConfirmCancel: true,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BookingActionCard(
                  ticket: ticket,
                  showWithoutActions: true,
                  onConfirmBooking: (type, catatan) async {
                    sentType = type;
                    sentNote = catatan;
                  },
                ),
              ),
            ),
          ),
        );

        expect(find.text('Konfirmasi Pakai'), findsOneWidget);
        expect(find.text('Info Pembatalan'), findsOneWidget);

        await tester.tap(find.text('Info Pembatalan'));
        await tester.pumpAndSettle();

        expect(find.text('Informasikan Pembatalan Jadwal'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Rapat dipindahkan');
        await tester.tap(find.text('Kirim Informasi'));
        await tester.pumpAndSettle();

        expect(sentType, 'confirmed_cancel');
        expect(sentNote, 'Rapat dipindahkan');
      },
    );

    testWidgets(
      'Admin sees confirmation info banner even when action buttons are hidden',
      (tester) async {
        final ticket = _makeBookingTicket(
          confirmationStatus: 'confirmed_use',
          confirmationLabel: 'Terkonfirmasi Dipakai',
          confirmationNote: 'Sudah digunakan sesuai jadwal',
          confirmedBy: 'Siti Pemohon',
          confirmedAt: '2026-12-11T08:45:00+07:00',
          canConfirmUse: false,
          canConfirmCancel: false,
          canFinishEarly: false,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: BookingActionCard(
                  ticket: ticket,
                  showWithoutActions: false,
                ),
              ),
            ),
          ),
        );

        expect(find.text('Terkonfirmasi Dipakai'), findsOneWidget);
        expect(
          find.text('Catatan: Sudah digunakan sesuai jadwal'),
          findsOneWidget,
        );
        expect(find.text('Konfirmasi Pakai'), findsNothing);
        expect(find.text('Info Pembatalan'), findsNothing);
      },
    );
  });
}
