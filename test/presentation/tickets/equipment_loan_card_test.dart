import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/equipment_loan_card.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/handover_asset_sheet.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/report_return_asset_sheet.dart';
import 'package:halo_apu_mobile/presentation/tickets/widgets/return_asset_sheet.dart';
import 'package:image_picker/image_picker.dart';

TicketModel _makeLoanTicket({
  String status = 'solve',
  String? statusPeminjaman,
  bool canSerahkan = false,
  bool canLaporKembali = false,
  bool canKembalikan = false,
  String? diserahkanAt,
  String? diserahkanOleh,
  String? penerimaAlat,
  String? kondisiSerah,
  String? catatanSerah,
  String? pengembalianDiajukanAt,
  String? catatanPengajuanKembali,
  String? dikembalikanAt,
  String? diterimaKembaliOleh,
  String? kondisiKembali,
  String? catatanKembali,
  List<Map<String, dynamic>>? lampiranSerah,
  List<Map<String, dynamic>>? lampiranPengajuanKembali,
  List<Map<String, dynamic>>? lampiranKembali,
}) {
  return TicketModel.safeFromJson({
    'id': '160-864-5',
    'title': 'Peminjaman Alat',
    'category': 'Peminjaman Alat',
    'status': status,
    'createdAt': '2026-11-25T08:00:00Z',
    'requesterName': 'Budi Peminjam',
    'wajib_kembali': true,
    'alat_text': 'Infokus, Kabel HDMI',
    'rentang_waktu': '25 Nov 2026 - 26 Nov 2026',
    'status_peminjaman': statusPeminjaman,
    'can_serahkan': canSerahkan,
    'can_lapor_kembali': canLaporKembali,
    'can_kembalikan': canKembalikan,
    'diserahkan_at': diserahkanAt,
    'diserahkan_oleh': diserahkanOleh,
    'penerima_alat': penerimaAlat,
    'kondisi_serah': kondisiSerah,
    'catatan_serah': catatanSerah,
    'pengembalian_diajukan_at': pengembalianDiajukanAt,
    'catatan_pengajuan_kembali': catatanPengajuanKembali,
    'dikembalikan_at': dikembalikanAt,
    'diterima_kembali_oleh': diterimaKembaliOleh,
    'kondisi_kembali': kondisiKembali,
    'catatan_kembali': catatanKembali,
    'lampiran_serah': lampiranSerah,
    'lampiran_pengajuan_kembali': lampiranPengajuanKembali,
    'lampiran_kembali': lampiranKembali,
  });
}

void main() {
  testWidgets('EquipmentLoanCard admin mode shows handover & direct return buttons when awaiting handover', (tester) async {
    var handoverTapped = false;
    var returnTapped = false;

    final ticket = _makeLoanTicket(
      statusPeminjaman: 'Menunggu Diserahkan',
      canSerahkan: true,
      canKembalikan: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EquipmentLoanCard(
              ticket: ticket,
              canManage: true,
              onHandover: () => handoverTapped = true,
              onReturn: () => returnTapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Siklus Peminjaman Alat'), findsOneWidget);
    expect(find.text('Menunggu Diserahkan'), findsOneWidget);
    expect(find.text('Tandai Sudah Dikasih'), findsOneWidget);
    expect(find.text('Langsung Tandai Dikembalikan'), findsOneWidget);
    expect(find.text('Tandai Sudah Dikembalikan'), findsNothing);

    await tester.tap(find.text('Tandai Sudah Dikasih'));
    expect(handoverTapped, isTrue);

    await tester.tap(find.text('Langsung Tandai Dikembalikan'));
    expect(returnTapped, isTrue);
  });

  testWidgets('EquipmentLoanCard admin mode shows return button only after handover', (tester) async {
    var returnTapped = false;

    final ticket = _makeLoanTicket(
      statusPeminjaman: 'Sedang Dipinjam',
      canSerahkan: false,
      canKembalikan: true,
      diserahkanAt: '25 Nov 2026, 09:00',
      diserahkanOleh: 'Operator GA',
      penerimaAlat: 'Budi Peminjam',
      kondisiSerah: 'baik',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EquipmentLoanCard(
              ticket: ticket,
              canManage: true,
              onReturn: () => returnTapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Sedang Dipinjam'), findsOneWidget);
    expect(find.text('Tandai Sudah Dikasih'), findsNothing);
    expect(find.text('Langsung Tandai Dikembalikan'), findsNothing);
    expect(find.text('Tandai Sudah Dikembalikan'), findsOneWidget);
    expect(find.text('Bagus (Baik)'), findsOneWidget);
    expect(find.text('Penerima: Budi Peminjam'), findsOneWidget);

    await tester.tap(find.text('Tandai Sudah Dikembalikan'));
    expect(returnTapped, isTrue);
  });

  testWidgets('EquipmentLoanCard user mode (canManage=false) is read-only and displays condition, notes & attachments', (tester) async {
    final ticket = _makeLoanTicket(
      statusPeminjaman: 'Dikembalikan',
      canSerahkan: true,
      canKembalikan: true,
      diserahkanAt: '25 Nov 2026, 09:00',
      diserahkanOleh: 'Operator GA',
      penerimaAlat: 'Budi Peminjam',
      kondisiSerah: 'tidak_lengkap',
      catatanSerah: 'Tas belum dibawa',
      dikembalikanAt: '25 Nov 2026, 17:00',
      diterimaKembaliOleh: 'Supervisor GA',
      kondisiKembali: 'rusak',
      catatanKembali: 'Lensa tergores',
      lampiranSerah: [
        {'id': 1, 'fileName': 'dokumen_serah.pdf', 'mimeType': 'application/pdf', 'fileSize': 4096},
      ],
      lampiranKembali: [
        {'id': 2, 'fileName': 'dokumen_kembali.pdf', 'mimeType': 'application/pdf', 'fileSize': 8192},
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EquipmentLoanCard(
              ticket: ticket,
              canManage: false,
            ),
          ),
        ),
      ),
    );

    // No action buttons in read-only mode
    expect(find.text('Tandai Sudah Dikasih'), findsNothing);
    expect(find.text('Langsung Tandai Dikembalikan'), findsNothing);
    expect(find.text('Tandai Sudah Dikembalikan'), findsNothing);

    expect(find.text('Dikembalikan'), findsOneWidget);
    expect(find.text('Kurang Lengkap'), findsOneWidget);
    expect(find.text('Rusak'), findsOneWidget);
    expect(find.text('"Tas belum dibawa"'), findsOneWidget);
    expect(find.text('"Lensa tergores"'), findsOneWidget);
    expect(find.text('Lampiran Serah-Terima (1)'), findsOneWidget);
    expect(find.text('Lampiran Pengembalian (1)'), findsOneWidget);
    expect(find.text('dokumen_serah.pdf'), findsOneWidget);
    expect(find.text('dokumen_kembali.pdf'), findsOneWidget);
  });

  testWidgets('EquipmentLoanCard shows shortcut badge when returned directly without handover', (tester) async {
    final ticket = _makeLoanTicket(
      statusPeminjaman: 'Dikembalikan',
      dikembalikanAt: '25 Nov 2026, 17:00',
      kondisiKembali: 'baik',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EquipmentLoanCard(ticket: ticket, canManage: false),
          ),
        ),
      ),
    );

    expect(find.text('Langsung dikembalikan'), findsOneWidget);
    expect(find.text('Bagus (Baik)'), findsOneWidget);
  });

  testWidgets('HandoverAssetSheet selects recipient & canonical condition and submits', (tester) async {
    int? submittedUserId;
    String? submittedKondisi;
    String? submittedCatatan;
    List<XFile>? submittedFiles;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HandoverAssetSheet(
            ticketId: '160-864-5',
            borrowerName: 'Budi Peminjam',
            equipmentText: 'Infokus',
            scheduleText: '25 Nov 2026',
            loadRecipients: ({int? ticketId, String? search}) async => {
              'success': true,
              'data': {
                'default_recipient': {'id': 1, 'name': 'Operator GA', 'username': 'ga_op'},
                'options': [
                  {
                    'id': 15,
                    'name': 'Budi Peminjam',
                    'username': 'budi',
                    'divisi': 'Marketing',
                    'is_requester': true,
                  },
                ],
              },
            },
            onConfirm: (userId, kondisi, catatan, attachments) async {
              submittedUserId = userId;
              submittedKondisi = kondisi;
              submittedCatatan = catatan;
              submittedFiles = attachments;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Otomatis: Operator GA (Anda)'), findsOneWidget);
    expect(find.text('Pemohon'), findsOneWidget);

    await tester.tap(find.text('Budi Peminjam').last);
    await tester.tap(find.text('Kurang Lengkap'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Lengkap dengan tas, charger, dan kabel HDMI'),
      'Tas tertinggal',
    );
    await tester.ensureVisible(find.text('Tandai Sudah Dikasih'));
    await tester.tap(find.text('Tandai Sudah Dikasih'));
    await tester.pumpAndSettle();

    expect(submittedUserId, 15);
    expect(submittedKondisi, 'tidak_lengkap');
    expect(submittedCatatan, 'Tas tertinggal');
    expect(submittedFiles, isEmpty);
  });

  testWidgets('ReturnAssetSheet displays direct-return banner when not handed over and submits canonical condition', (tester) async {
    String? submittedKondisi;
    String? submittedCatatan;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReturnAssetSheet(
            ticketId: '160-864-5',
            hasHandedOver: false,
            borrowerName: 'Budi Peminjam',
            equipmentText: 'Infokus',
            scheduleText: '25 Nov 2026',
            onConfirm: (kondisi, catatan, attachments) async {
              submittedKondisi = kondisi;
              submittedCatatan = catatan;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(
      find.text('Serah-terima belum ditandai; Anda tetap bisa langsung menyimpan pengembalian alat.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Rusak'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Contoh: Kabel lengkap dan tas bersih, atau ada goresan halus...'),
      'Lensa retak',
    );
    await tester.ensureVisible(find.text('Simpan Pengembalian'));
    await tester.tap(find.text('Simpan Pengembalian'));
    await tester.pumpAndSettle();

    expect(submittedKondisi, 'rusak');
    expect(submittedCatatan, 'Lensa retak');
  });

  testWidgets('EquipmentLoanCard requester mode shows Lapor Sudah Kembalikan button when canReportReturn is true', (tester) async {
    var reportTapped = false;

    final ticket = _makeLoanTicket(
      statusPeminjaman: 'Sedang Dipinjam',
      canSerahkan: false,
      canLaporKembali: true,
      canKembalikan: false,
      diserahkanAt: '25 Nov 2026, 09:00',
      diserahkanOleh: 'Operator GA',
      penerimaAlat: 'Budi Peminjam',
      kondisiSerah: 'baik',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EquipmentLoanCard(
              ticket: ticket,
              canManage: false,
              canReportReturn: true,
              onReportReturn: () => reportTapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Lapor Sudah Kembalikan'), findsOneWidget);
    expect(find.text('Tandai Sudah Dikembalikan'), findsNothing);

    await tester.tap(find.text('Lapor Sudah Kembalikan'));
    expect(reportTapped, isTrue);
  });

  testWidgets('EquipmentLoanCard displays Menunggu Konfirmasi Kembali block, requester attachments & operator confirmation button', (tester) async {
    var confirmTapped = false;

    final ticket = _makeLoanTicket(
      statusPeminjaman: 'Menunggu Konfirmasi Kembali',
      canSerahkan: true,
      canLaporKembali: false,
      canKembalikan: true,
      diserahkanAt: '25 Nov 2026, 09:00',
      diserahkanOleh: 'Operator GA',
      pengembalianDiajukanAt: '25 Nov 2026, 15:30',
      catatanPengajuanKembali: 'Sudah taruh di meja GA',
      lampiranPengajuanKembali: [
        {'id': 11, 'fileName': 'bukti_lapor.jpg', 'mimeType': 'image/jpeg', 'fileSize': 4096},
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EquipmentLoanCard(
              ticket: ticket,
              canManage: true,
              canReportReturn: false,
              onReturn: () => confirmTapped = true,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Menunggu Konfirmasi Kembali'), findsOneWidget);
    expect(find.text('Pemohon melaporkan alat sudah dikembalikan'), findsOneWidget);
    expect(find.text('Dilaporkan pada 25 Nov 2026, 15:30.'), findsOneWidget);
    expect(find.text('"Sudah taruh di meja GA"'), findsOneWidget);
    expect(find.text('Lampiran Laporan Pemohon (1)'), findsOneWidget);
    expect(find.text('bukti_lapor.jpg'), findsOneWidget);

    expect(find.text('Tandai Sudah Dikasih'), findsNothing);
    expect(find.text('Langsung Tandai Dikembalikan'), findsNothing);
    expect(find.text('Konfirmasi Pengembalian'), findsOneWidget);

    await tester.tap(find.text('Konfirmasi Pengembalian'));
    expect(confirmTapped, isTrue);
  });

  testWidgets('ReportReturnAssetSheet renders info banner and submits note & attachments', (tester) async {
    String? submittedCatatan;
    List<XFile>? submittedFiles;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportReturnAssetSheet(
            ticketId: '160-864-5',
            borrowerName: 'Budi Peminjam',
            equipmentText: 'Infokus',
            scheduleText: '25 Nov 2026',
            onConfirm: (catatan, attachments) async {
              submittedCatatan = catatan;
              submittedFiles = attachments;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Lapor Sudah Mengembalikan Alat'), findsOneWidget);
    expect(
      find.textContaining('Menunggu Konfirmasi Kembali'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(
        TextField,
        'Contoh: Alat sudah diletakkan di meja piket GA lengkap dengan tas & kabel HDMI...',
      ),
      'Sudah taruh di meja GA',
    );
    await tester.ensureVisible(find.text('Kirim Laporan Pengembalian'));
    await tester.tap(find.text('Kirim Laporan Pengembalian'));
    await tester.pumpAndSettle();

    expect(submittedCatatan, 'Sudah taruh di meja GA');
    expect(submittedFiles, isEmpty);
  });
}
