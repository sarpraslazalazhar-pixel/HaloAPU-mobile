# Modul 03 — Monitor Aset, Booking & Peminjaman Alat

> **Kode Modul:** `MOB-03`  
> **Cakupan Peran:** User (Pengaju), Admin / Operator / Koordinator / Super Admin  
> **Terakhir Diperbarui:** 2026-12-17  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini menangani pemantauan ketersediaan aset ruangan dan kendaraan secara langsung (*Live Monitor*), deteksi bentrok jadwal pemesanan pada formulir tiket, aksi konfirmasi pemakaian atau penyelesaian booking lebih awal, serta siklus lengkap serah terima dan pengembalian alat pada aplikasi mobile HaloAPU.

---

## 2. Daftar Fitur & Perilaku

### 2.1 Live Monitor Aset & Kalender (`/monitor`)
- **MonitorScreen** (`MonitorNotifier`, `MonitorRepository`) menyediakan dua tab utama:
  - **Tab Aset**: Daftar aset beserta status terkini (`MonitorAssetModel` — `namaAset`, `tipe`, `status`, `user`, `waktu`, `bookingId`, `ticketId`, `canFinishEarly`, serta status konfirmasi pengguna `userConfirmationStatus`, `userConfirmationLabel`, `userConfirmationNote`).
  - **Tab Kalender**: Jadwal reservasi terkelompok per tanggal (`MonitorCalendarModel` -> `MonitorCalendarItemModel`: `id`, `namaAset`, `tipe`, `status`, `user`, `waktu`, `rawStart`, `rawEnd`, `waktuHariIni`, `dayStartTime`, `dayEndTime`, `isMultiDay`, `dayIndex`, `totalDays`, `isFullDay`). Pada booking multi-hari, kartu `_CalendarBookingCard` menampilkan badge `Hari X/Y` beserta slot jam harian efektif dan label status yang ternormalisasi.
- **Strategi Cache & Refresh**:
  - Menampilkan cache lokal lebih dulu (`getCachedAssets()`, `getCachedCalendar()`) sebelum mengambil data terbaru secara paralel (`getAssets()`, `getCalendar()`), disertai indikator offline (`OfflineBanner`) dan waktu pembaruan terakhir (`lastUpdatedAt`).
  - Otomatis memicu `refresh()` ketika koneksi internet pulih (`connectivityProvider` berubah dari `false` ke `true`).
  - Setelah pengajuan tiket berhasil di `CreateTicketScreen`, cache `monitorAssetsKey()` dan `monitorCalendarKey()` langsung diinvalidasi dan `monitorProvider.notifier.refresh()` dipanggil agar jadwal reservasi langsung terbarui.
  - Mendukung penyelesaian booking lebih awal langsung dari kartu aset yang memenuhi `canFinishEarly`.

### 2.2 Validasi Jadwal & Deteksi Bentrok Booking
- **`AssetBookingScheduleWidget` & `BookingScheduleValidator`**:
  - Terintegrasi pada alur pembuatan tiket kategori booking ruangan/kendaraan (`/tickets/create`).
  - Mendukung tampilan dan perhitungan slot reservasi baik booking 1 hari maupun multi-hari (`overlapsDate()`, `overlapsDateRange()`, deduplikasi `dedupKey`, serta ringkasan rentang tanggal & jam pilihan pengguna).
  - Memeriksa rentang waktu pengguna (`UserBookingTime`) apakah valid (`isInvalidRange`: jam mulai >= jam selesai pada tanggal mulai == tanggal selesai) serta memeriksa benturan terhadap jadwal aktif di kalender monitor baik pada booking 1 hari (`ParsedTimeRange.overlaps`) maupun bentrok 1-hari vs multi-hari dan multi-hari vs multi-hari (`startDateTimeLocal`..`endDateTimeLocal`).

### 2.3 Konfirmasi Pemakaian & Penyelesaian Booking (`BookingActionCard`)
- Menampilkan informasi aset booking (`ticket.bookingNamaAset`) pada detail tiket non-peminjaman alat (atau saat memiliki status/aksi konfirmasi).
- Mendukung aksi:
  - **Konfirmasi Pemakaian / Pembatalan (`onConfirmBooking`)**: aktif ketika `ticket.canConfirmBookingUse` atau `ticket.canConfirmBookingCancel` bernilai `true`; status `confirmed_cancel` ditandai khusus sebagai informasi pembatalan untuk petugas beserta timestamp (`ticket.bookingUserConfirmedAt`).
  - **Selesaikan Lebih Awal (`onFinishEarly`)**: aktif ketika `ticket.canFinishBookingEarly` bernilai `true`.

### 2.4 Siklus Peminjaman Alat (`EquipmentLoanCard` & Bottom Sheets)
- **Kartu Status Peminjaman (`EquipmentLoanCard`)**:
  - Memvisualisasikan tahap siklus alat: `isSudahDiserahkan`, `isPengembalianDiajukan`, `isSudahDikembalikan`, kasus bypass langsung kembali (`!hasHandedOver && isReturned`), dan status keterlambatan (`ticket.statusPeminjaman == 'Belum Dikembalikan'`).
  - Pill status dirender seragam melalui `resolveLoanStatusVisual(ticket)` dan menampilkan galeri lampiran bukti tiap fase (`lampiranSerah`, `lampiranPengajuanKembali`, `lampiranKembali`).
- **Tiga Bottom Sheet Transaksi**:
  1. **`HandoverAssetSheet` (Serah Terima Awal)**: Memilih penerima (`penerimaUserId`, mendukung pencarian via `LoadRecipientsFn`), memilih kondisi aset, mengisi catatan, dan melampirkan bukti gambar/dokumen.
  2. **`ReportReturnAssetSheet` (Pengajuan Pengembalian)**: Digunakan pihak peminjam/pengguna untuk mengajukan pengembalian disertai catatan dan lampiran bukti.
  3. **`ReturnAssetSheet` (Konfirmasi Pengembalian Admin)**: Digunakan petugas untuk mengonfirmasi penerimaan alat (`kondisi`, `catatan`, `attachments`), baik setelah serah terima maupun tanpa tahap serah terima awal (`hasHandedOver = false`).

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Pencegahan Double-Booking**: Rentang jam booking divalidasi di sisi klien melalui `BookingScheduleValidator` / `AssetBookingScheduleWidget` sebelum dikirim, dan tetap divalidasi ulang oleh backend Laravel saat pembuatan tiket.
- **Standarisasi Lampiran Bukti Alat (`loan_sheet_components.dart`)**:
  - Pemilih lampiran pada lembar serah terima, pengajuan pengembalian, dan konfirmasi pengembalian memakai `AttachmentService` (kamera/galeri maupun berkas dokumen seperti PDF, Word, Excel, PowerPoint, CSV, ZIP) serta menjaga keutuhan `path` berkas di `XFile`.
- **Ketahanan Offline**: Saat offline, halaman Monitor tetap menampilkan snapshot terakhir dari `CacheService` tanpa menghapus data cache yang masih valid.

---

## 4. Arsitektur Teknis & Pemetaan Kode

### Rute Navigasi
| Rute | Layar | Keterangan |
| :--- | :--- | :--- |
| `/monitor` | `MonitorScreen` | Pantauan aset langsung & kalender booking |
| `/tickets/create` | `CreateTicketScreen` | Menggunakan `AssetBookingScheduleWidget` |
| `/tickets/user/detail`, `/tickets/admin/detail` | `UserTicketDetailScreen`, `AdminTicketDetailScreen` | Merender `BookingActionCard` & `EquipmentLoanCard` |

### Repositories, Services, Providers, Models & Widgets
- **Repository & Services**: `lib/data/repositories/monitor_repository.dart`, `lib/core/services/ticket_service.dart`, `lib/core/services/attachment_service.dart`.
- **Utils**: `lib/core/utils/booking_schedule_validator.dart`.
- **Providers**: `lib/presentation/dashboard/providers/monitor_provider.dart` (`monitorProvider`, `MonitorNotifier`, `MonitorState`).
- **Models**: `lib/domain/models/monitor_asset_model.dart` (`MonitorAssetModel`), `lib/domain/models/monitor_calendar_model.dart` (`MonitorCalendarModel`, `MonitorCalendarItemModel`), `lib/domain/models/ticket_model.dart`.
- **Screens & Widgets**:
  - `lib/presentation/dashboard/monitor_screen.dart` (`MonitorScreen`)
  - `lib/presentation/tickets/widgets/asset_booking_schedule_widget.dart`
  - `lib/presentation/tickets/widgets/booking_action_card.dart` (`BookingActionCard`)
  - `lib/presentation/tickets/widgets/equipment_loan_card.dart` (`EquipmentLoanCard`)
  - `lib/presentation/tickets/widgets/handover_asset_sheet.dart` (`HandoverAssetSheet`)
  - `lib/presentation/tickets/widgets/report_return_asset_sheet.dart` (`ReportReturnAssetSheet`)
  - `lib/presentation/tickets/widgets/return_asset_sheet.dart` (`ReturnAssetSheet`)
  - `lib/presentation/tickets/widgets/loan_sheet_components.dart`

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Cache Lokal (`CacheService` / Hive)**: Snapshot aset dan kalender monitor disimpan melalui `MonitorRepository.getCachedAssets()` dan `getCachedCalendar()`.
- **Test Terkait**:
  - `test/core/utils/booking_schedule_validator_test.dart`
  - `test/domain/models/equipment_loan_model_test.dart`
  - `test/presentation/dashboard/monitor_screen_test.dart`
  - `test/presentation/tickets/booking_finish_early_test.dart`
  - `test/presentation/tickets/booking_user_confirmation_test.dart`
  - `test/presentation/tickets/equipment_loan_card_test.dart`
  - `test/presentation/tickets/widgets/asset_booking_schedule_widget_test.dart`

---

## 6. Riwayat Perubahan & Perbaikan
<!--
PANDUAN PEMBARUAN (WAJIB UNTUK AGENT & DEVELOPER):
Setiap ada bugfix, peningkatan, atau perubahan fitur pada modul ini:
1. Perbarui bagian 2–5 di atas jika perilaku, rute, model, atau aturan berubah.
2. Tambahkan entri baru DI PALING ATAS tabel di bawah ini dengan format:
   | YYYY-MM-DD | `Fix`/`Feat`/`Refactor`/`Perf`/`Security`/`Docs` | Ringkasan perubahan & dampaknya | `<commit / file>` |
-->

| Tanggal | Tipe | Ringkasan Perubahan & Perbaikan | Referensi |
| :--- | :--- | :--- | :--- |
| 2026-12-17 | `Fix` | Dukung reservasi kendaraan & ruangan multi-hari pada `MonitorCalendarItemModel`, badge `Hari X/Y` di `MonitorScreen`, deteksi bentrok & slot harian di `AssetBookingScheduleWidget`, serta invalidasi cache monitor otomatis di `CreateTicketScreen`. | `lib/domain/models/monitor_calendar_model.dart`, `lib/presentation/dashboard/monitor_screen.dart`, `lib/presentation/tickets/widgets/asset_booking_schedule_widget.dart`, `lib/presentation/tickets/create_ticket_screen.dart` |
| 2026-12-16 | `Docs` | Dokumentasi awal modul Monitor Aset, Booking & Peminjaman Alat mobile berdasarkan codebase aktual. | `docs/modules/03-monitor-booking-dan-peminjaman-alat.md` |
| 2026-12-16 | `Fix` | Perbarui pemilih bukti lampiran pada `loan_sheet_components.dart` agar mendukung dokumen via `AttachmentService` dan menyertakan `path` eksplisit pada `XFile.fromData`. | `lib/presentation/tickets/widgets/loan_sheet_components.dart` |
