import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:halo_apu_mobile/domain/models/ticket_model.dart';

void main() {
  test('TicketModel.safeFromJson parses all equipment loan handover & return fields', () {
    final rawJson = {
      'id': '160-864-5',
      'title': 'Peminjaman Alat',
      'category': 'Peminjaman Alat',
      'status': 'solve',
      'createdAt': '2026-11-25T08:00:00Z',
      'requesterName': 'Budi Peminjam',
      'description': jsonEncode({
        'Pilih Alat': 'Infokus, Kabel HDMI',
        'Keperluan': 'Rapat Divisi',
      }),
      'wajib_kembali': true,
      'diserahkan_at': '25 Nov 2026, 09:00',
      'diserahkan_oleh': 'Operator GA',
      'penerima_alat': 'Budi Peminjam',
      'penerima_alat_user_id': 15,
      'kondisi_serah': 'tidak_lengkap',
      'catatan_serah': 'Tas proyektor tidak tersedia',
      'dikembalikan_at': '25 Nov 2026, 17:00',
      'diterima_kembali_oleh': 'Supervisor GA',
      'kondisi_kembali': 'rusak',
      'catatan_kembali': 'Port HDMI longgar',
      'status_peminjaman': 'Dikembalikan',
      'alat_text': 'Infokus, Kabel HDMI',
      'rentang_waktu': '25 Nov 2026 - 25 Nov 2026',
      'can_serahkan': false,
      'can_kembalikan': false,
      'lampiran_serah': [
        {
          'id': 1,
          'fileName': 'foto_serah.jpg',
          'mimeType': 'image/jpeg',
          'fileSize': 10240,
          'path': 'storage/ticket-attachments/1/serah.jpg',
          'url': 'http://localhost/storage/ticket-attachments/1/serah.jpg',
        },
      ],
      'lampiran_kembali': [
        {
          'id': 2,
          'fileName': 'berita_acara.pdf',
          'mimeType': 'application/pdf',
          'fileSize': 20480,
          'path': 'storage/ticket-attachments/1/kembali.pdf',
          'url': 'http://localhost/storage/ticket-attachments/1/kembali.pdf',
        },
      ],
    };

    final ticket = TicketModel.safeFromJson(rawJson);

    expect(ticket.isPengembalianAlat, isTrue);
    expect(ticket.isSudahDiserahkan, isTrue);
    expect(ticket.diserahkanAtFormatted, '25 Nov 2026, 09:00');
    expect(ticket.diserahkanOleh, 'Operator GA');
    expect(ticket.penerimaAlat, 'Budi Peminjam');
    expect(ticket.penerimaAlatUserId, 15);
    expect(ticket.kondisiSerah, 'tidak_lengkap');
    expect(ticket.catatanSerah, 'Tas proyektor tidak tersedia');
    expect(ticket.isSudahDikembalikan, isTrue);
    expect(ticket.dikembalikanAtFormatted, '25 Nov 2026, 17:00');
    expect(ticket.diterimaKembaliOleh, 'Supervisor GA');
    expect(ticket.kondisiKembali, 'rusak');
    expect(ticket.catatanKembali, 'Port HDMI longgar');
    expect(ticket.statusPeminjaman, 'Dikembalikan');
    expect(ticket.alatText, 'Infokus, Kabel HDMI');
    expect(ticket.rentangWaktu, '25 Nov 2026 - 25 Nov 2026');
    expect(ticket.canSerahkan, isFalse);
    expect(ticket.canKembalikan, isFalse);
    expect(ticket.lampiranSerah.length, 1);
    expect(ticket.lampiranSerah.first['fileName'], 'foto_serah.jpg');
    expect(ticket.lampiranKembali.length, 1);
    expect(ticket.lampiranKembali.first['fileName'], 'berita_acara.pdf');

    // summaryItems must not leak any internal loan keys
    final summaryKeys = ticket.summaryItems.map((e) => e.key.toLowerCase()).toList();
    expect(summaryKeys, containsAll(['pilih alat', 'keperluan']));
    expect(summaryKeys.length, 2);
  });

  test('TicketModel.safeFromJson parses requester return report fields without leaking keys', () {
    final ticket = TicketModel.safeFromJson({
      'id': '160-864-9',
      'title': 'Peminjaman Alat',
      'category': 'Peminjaman Alat',
      'status': 'solve',
      'createdAt': '2026-11-25T08:00:00Z',
      'requesterName': 'Budi Peminjam',
      'description': jsonEncode({
        'Pilih Alat': 'Infokus',
      }),
      'wajib_kembali': true,
      'diserahkan_at': '25 Nov 2026, 09:00',
      'pengembalian_diajukan_at': '25 Nov 2026, 15:30',
      'catatan_pengajuan_kembali': 'Sudah diletakkan di meja GA',
      'can_lapor_kembali': true,
      'status_peminjaman': 'Menunggu Konfirmasi Kembali',
      'lampiran_pengajuan_kembali': [
        {
          'id': 9,
          'fileName': 'foto_lapor_kembali.jpg',
          'mimeType': 'image/jpeg',
          'fileSize': 12345,
          'path': 'storage/ticket-attachments/1/lapor.jpg',
          'url': 'http://localhost/storage/ticket-attachments/1/lapor.jpg',
        },
      ],
    });

    expect(ticket.isPengembalianDiajukan, isTrue);
    expect(ticket.pengembalianDiajukanAtFormatted, '25 Nov 2026, 15:30');
    expect(ticket.catatanPengajuanKembali, 'Sudah diletakkan di meja GA');
    expect(ticket.canLaporKembali, isTrue);
    expect(ticket.statusPeminjaman, 'Menunggu Konfirmasi Kembali');
    expect(ticket.lampiranPengajuanKembali.length, 1);
    expect(ticket.lampiranPengajuanKembali.first['fileName'], 'foto_lapor_kembali.jpg');

    final summaryKeys = ticket.summaryItems.map((e) => e.key.toLowerCase()).toList();
    expect(summaryKeys, ['pilih alat']);
  });

  test('normalizeKondisiKey and formatKondisiLabel normalize canonical and legacy labels', () {
    expect(TicketModel.normalizeKondisiKey('baik'), 'baik');
    expect(TicketModel.normalizeKondisiKey('Baik'), 'baik');
    expect(TicketModel.normalizeKondisiKey('Bagus (Baik)'), 'baik');
    expect(TicketModel.normalizeKondisiKey('tidak_lengkap'), 'tidak_lengkap');
    expect(TicketModel.normalizeKondisiKey('Tidak Lengkap'), 'tidak_lengkap');
    expect(TicketModel.normalizeKondisiKey('Kurang Lengkap'), 'tidak_lengkap');
    expect(TicketModel.normalizeKondisiKey('rusak'), 'rusak');
    expect(TicketModel.normalizeKondisiKey('Rusak'), 'rusak');
    expect(TicketModel.normalizeKondisiKey(null), 'baik');

    expect(TicketModel.formatKondisiLabel('baik'), 'Bagus (Baik)');
    expect(TicketModel.formatKondisiLabel('tidak_lengkap'), 'Kurang Lengkap');
    expect(TicketModel.formatKondisiLabel('tidak lengkap'), 'Kurang Lengkap');
    expect(TicketModel.formatKondisiLabel('rusak'), 'Rusak');
    expect(TicketModel.formatKondisiLabel(null), 'Bagus (Baik)');
  });

  test('room booking named Peminjaman Ruangan is not misclassified as equipment loan', () {
    final ticket = TicketModel.safeFromJson({
      'id': '2026-001',
      'title': 'Peminjaman Ruangan Rapat Lantai 2',
      'category': 'Peminjaman Ruangan',
      'status': 'on_proses',
      'createdAt': '2026-12-03T08:00:00Z',
      'requesterName': 'Siti Pemohon',
      'description': jsonEncode({
        'Ruangan': 'Ruang Rapat A',
        'Keperluan': 'Koordinasi',
      }),
      'wajib_kembali': false,
      'is_equipment_loan': false,
      'has_booking': true,
      'booking_id': 77,
      'booking_nama_aset': 'Ruang Rapat A',
      'booking_tipe': 'Ruangan',
      'booking_status': 'on_proses',
      'booking_status_label': 'Sedang Dipakai',
      'booking_waktu': '03 Des 2026, 09:00 - 12:00',
      'can_finish_booking_early': true,
    });

    expect(ticket.isEquipmentLoan, isFalse);
    expect(ticket.isPengembalianAlat, isFalse);
    expect(ticket.hasBooking, isTrue);
    expect(ticket.canFinishBookingEarly, isTrue);
    expect(ticket.bookingNamaAset, 'Ruang Rapat A');

    final summaryKeys = ticket.summaryItems.map((e) => e.key.toLowerCase()).toList();
    expect(summaryKeys, containsAll(['ruangan', 'keperluan']));
    expect(summaryKeys.length, 2);
  });

  test('fallback loan classification handles omitted is_equipment_loan and vehicles safely', () {
    final roomFallback = TicketModel.safeFromJson({
      'id': '2026-002',
      'title': 'Peminjaman Ruang Auditorium',
      'category': 'Peminjaman Ruangan',
      'status': 'solve',
      'createdAt': '2026-12-03T08:00:00Z',
      'requesterName': 'Andi',
      'has_booking': true,
      'booking_id': 88,
      'booking_tipe': 'Ruangan',
      'can_finish_booking_early': true,
    });
    expect(roomFallback.isEquipmentLoan, isFalse);
    expect(roomFallback.isPengembalianAlat, isFalse);

    final vehicleExplicitFalse = TicketModel.safeFromJson({
      'id': '2026-003',
      'title': 'Peminjaman Kendaraan Operasional',
      'category': 'Peminjaman Kendaraan',
      'status': 'solve',
      'createdAt': '2026-12-03T08:00:00Z',
      'requesterName': 'Andi',
      'wajib_kembali': true,
      'is_equipment_loan': false,
      'has_booking': true,
      'booking_id': 89,
      'booking_tipe': 'Kendaraan',
      'can_finish_booking_early': false,
    });
    expect(vehicleExplicitFalse.isEquipmentLoan, isFalse);
    expect(vehicleExplicitFalse.isPengembalianAlat, isFalse);

    final legacyLoanFallback = TicketModel.safeFromJson({
      'id': '2026-004',
      'title': 'Permintaan Proyektor',
      'category': 'Peminjaman Alat',
      'status': 'solve',
      'createdAt': '2026-12-03T08:00:00Z',
      'requesterName': 'Andi',
    });
    expect(legacyLoanFallback.isEquipmentLoan, isTrue);
    expect(legacyLoanFallback.isPengembalianAlat, isTrue);
  });
}
