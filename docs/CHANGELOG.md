# Changelog Aplikasi Halo APU Mobile

<!--
PANDUAN PEMBARUAN (WAJIB UNTUK AGENT & DEVELOPER):
File ini mencatat perubahan besar lintas modul dan pencapaian rilis tingkat aplikasi.
Untuk perbaikan/fitur kecil pada satu modul saja, cukup catat di tabel bagian 6 pada file modul `docs/modules/XX-*.md` terkait.
Untuk rilis fitur besar atau perubahan lintas modul:
1. Perbarui `## 6. Riwayat Perubahan & Perbaikan` di masing-masing file modul yang terdampak.
2. Tambahkan entri ringkas di bagian paling atas changelog ini beserta tautan ke modul terkait.
-->

> Daftar riwayat rilis dan perubahan signifikan aplikasi **Halo APU Mobile**. Untuk rincian teknis per modul beserta histori lengkap per perbaikan, lihat masing-masing file di [docs/modules/](README.md#daftar-modul-halo-apu-mobile).

---

## [2026-12-22] Modul Jadwal & Monitoring Kebersihan OB (`MOB-09`, `MOB-01`)
- **Operasional OB & Monitoring (`MOB-09`)**: Menambahkan dashboard khusus `ob` (`/cleaning/ob`), scanner QR `mobile_scanner` (`/cleaning/scan`), halaman checklist (`/cleaning/checklist`) dengan timer `HH:MM:SS`, foto bukti kamera-only terkompresi WebP `<= 1280px` (`flutter_image_compress`), antrean offline persisten `PendingCleaningService`, pintasan **Laporkan Kerusakan Ruangan** menuju `CreateTicketScreen` (`initialLocationNote`), bottom sheet read-only (`CleaningRoomInfoSheet`) bagi Admin non-OB/`ob_report`/`superadmin`, layar Monitoring OB (`/cleaning/monitor`), serta mengganti kartu `Notifikasi` pada grid Aksi Cepat dashboard Admin menjadi **Scan Tugas OB**.
- **Autentikasi & Role (`MOB-01`)**: Menambahkan parsing `role`, `roles`, `permissions` beserta getter `isOb`/`isObReport`/`isSuperAdminRole` pada `UserProfile`, redirect login/splash otomatis role `ob` ke `/cleaning/ob`, serta integrasi rekonsiliasi/pembersihan `PendingCleaningService` pada `SessionManager`, `AuthService`, dan `AuthRepository`.

## [2026-12-17] Bundling Skema Form `/api/services` & Blokir Pengajuan Offline Tanpa Form
- **Pre-Cache Seketika Sejak Buka Aplikasi (`MOB-02`)**: `TicketService.getServices()` dan `TicketRepository.getServices()` otomatis menyemaikan cache `form_fields_<subUnitId>` (`seedEmbeddedFormFieldsCache`) dari field terbundel pada `GET /api/services`, serta dipanaskan langsung setelah login sukses (`main.dart`) sehingga formulir siap offline meski user belum membuka halaman **Buat Tiket**.
- **Guard Form Offline & Validasi Wajib Ulang (`MOB-02`)**: `CreateTicketScreen` kini menandai sub-unit yang skemanya belum ter-cache, menonaktifkan tombol langkah (`Memuat Formulir...` / `Formulir Belum Tersedia`) ketika skema belum dimuat/gagal offline agar tiket tidak pernah lolos tanpa isi form, memvalidasi ulang field wajib (`checkbox == true`, teks non-spasi) serta upload wajib sebelum antre/kirim di `_submitTicket()`, memuat ulang form otomatis saat kembali online, dan menghapus SnackBar error lama saat validasi berturut-turut (`create_ticket_offline_form_guard_test.dart`, `offline_resilience_test.dart`).

## [2026-12-17] Perbaikan Tampilan & Deteksi Bentrok Booking Multi-Hari
- **Live Monitor & Jadwal Reservasi (`MOB-03`)**: Memperbarui `MonitorCalendarItemModel` dan `MonitorScreen` untuk menampilkan metadata booking multi-hari (`Hari X/Y`, slot jam harian `waktuHariIni` / `dayStartTime`–`dayEndTime`) beserta normalisasi label status.
- **Formulir Tiket & Cache (`MOB-03`, `MOB-02`)**: Memperbarui `AssetBookingScheduleWidget` untuk menghitung slot terpakai harian dan mendeteksi bentrok lintas hari (`overlapsDate()`, `overlapsDateRange()`, `startDateTimeLocal`..`endDateTimeLocal`) dengan deduplikasi `dedupKey`, serta menginvalidasi cache `monitorAssetsKey()` / `monitorCalendarKey()` dan memanggil `monitorProvider.notifier.refresh()` setelah tiket dibuat.

## [2026-12-16] Overhaul Antrean Tiket Offline End-to-End & Anti-Duplikat API
- **Antrean Offline & Lampiran Persisten (`MOB-02`)**: Memperkenalkan model `PendingTicketItem` (`pending_ticket_model.dart`), penyalinan berkas lampiran foto/dokumen ke `<appSupportDir>/offline_queue/<queueId>/` agar tidak terhapus oleh OS, penyimpanan error validasi (`failed` / `authRequired`) tanpa penghapusan diam-diam, serta mode **Edit di Form** di `CreateTicketScreen`.
- **UI Antrean & Auto-Sync Multi-Trigger (`MOB-02`, `MOB-07`, `MOB-01`)**: Menambahkan `PendingTicketQueueSection` + `PendingTicketQueueSheet` pada daftar tiket & `OfflineBanner`, `pendingTicketsProvider`, pre-warm katalog & form dinamis (`TicketService.prewarmOfflineCatalog()`), sync ulang saat `resumed`/re-login/timer `45s`, serta isolasi kepemilikan `ownerKey` ketika sesi berakhir `401`.
- **Anti-Duplikat Server**: Mengirim header `X-Idempotency-Key` pada `POST /api/tickets` selaras dengan guard idempotensi `Cache::lock` di backend Laravel.

## [2026-12-16] Dukungan Unggah Dokumen PDF, Word, Excel, PowerPoint, RTF, ODF & ZIP + Dokumentasi Modular
- **Tiketing & Lampiran (`MOB-02`, `MOB-03`)**: Mengganti filter `FileType.custom` pada `file_picker` menjadi `FileType.any` via `AttachmentService.pickDocumentFiles()` agar file non-gambar di seluruh file manager Android selalu dapat dipilih, lalu memvalidasi ekstensi (`jpg, jpeg, png, webp, pdf, doc, docx, xls, xlsx, ppt, pptx, csv, rtf, odt, ods, odp, zip`) dan ukuran maks 3 MB di klien.
- **Perbaikan `XFile` & Dialog Status Admin (`MOB-02`)**: Memprioritaskan path file asli (dan menyertakan `path:` pada `XFile.fromData`) agar nama/ekstensi dokumen tidak hilang di Android/IO serta tersimpan di draf/antrean offline; menambahkan pilihan **Kamera / Galeri / Dokumen** pada dialog konfirmasi status admin dan ikon tipe file yang jelas di seluruh preview lampiran.
- **Dokumentasi (`AGENTS.md`, `CLAUDE.md`, `docs/`)**: Menyusun dokumentasi modular lengkap (`MOB-01` s.d. `MOB-08`), [Arsitektur Sistem](architecture.md), dan [Panduan Build & Rilis](build-and-release.md).

## [v1.1.0+5] Konfirmasi Booking Info-Only & Ketahanan Offline/Sinyal Lemah (`1df42a1`)
- **Booking & Monitor (`MOB-03`)**: Menambahkan aksi konfirmasi pemakaian / pembatalan booking info-only pada detail tiket serta penyelarasan validasi jadwal.
- **Offline & Ketahanan Jaringan (`MOB-07`, `MOB-02`)**: Memperkuat `NetworkResilience`, SWR cache (`CacheService`), `PendingTicketService`, dan indikator `OfflineBanner`.
- **Rilis (`MOB-08`)**: Menaikkan versi paket di `pubspec.yaml` menjadi `1.1.0+5`.

## [v1.0.3+] Fitur Ibadah & Sapaan Waktu Otomatis (`7126d7a`, `2797227`)
- **Ibadah (`MOB-06`)**: Merilis fitur Jadwal Shalat (`myquran.com` + 25 kota fallback), Dzikir Pagi & Petang Ust. Yazid Jawas (`assets/data/dzikir_yazid_jawas.json` 100% offline dengan tasbih interaktif), dan Al-Qur'an Digital (`equran.id` dengan bookmark & LRU cache 15 surah) untuk User & Admin. Lihat [Catatan Rilis Fitur Ibadah](releases/RELEASE-NOTES-IBADAH.md).
- **Dasbor (`MOB-04`)**: Menambahkan sapaan waktu otomatis (`TimeGreetingText`) dan kartu akses cepat Ibadah (`IbadahHubCard`).

## [v1.0.3] Tab Pinjam & Fasilitas, Selesai Ruangan Lebih Awal & Scope Pinjam Alat (`630a25e`, `8a199fd`, `3ef15ac`)
- **Monitor & Peminjaman (`MOB-03`)**: Menyempurnakan tampilan ruangan `MonitorScreen`, kartu peminjaman ruangan admin, tombol selesai pemakaian lebih awal (`BookingActionCard`), tab `peminjaman_fasilitas` untuk User, serta pemisahan scope `Peminjaman Alat` admin GA vs `Pinjam & Fasilitas` admin non-GA.

## [v1.0.2] Paritas Serah-Terima Alat, Edit Komentar & Jeda Jam Kerja (`4b9b714`, `961e571`)
- **Peminjaman Alat & Tiket (`MOB-03`, `MOB-02`)**: Menambahkan alur serah-terima (`HandoverAssetSheet`), lapor kembali (`ReportReturnAssetSheet`), pengembalian alat (`ReturnAssetSheet`), tab `peminjaman_alat` operator, edit komentar (`EditCommentSheet`), pemberitahuan jeda jam kerja (`TicketWorkHoursNotice`), dan perbaikan form cabang `multi_pilih`.

## [v1.0.1+] Background Worker Native Android, In-App Update & Penguatan Sesi (`a45dc6b`, `b800508`, `3663f32`, `f5dd8d5`, `5855d4f`, `296dd6b`, `3b1f29f`)
- **Notifikasi (`MOB-05`)**: Menambahkan `HaloApuNotificationWorker` + `SecureWorkerStore` di Kotlin/WorkManager sebagai fallback ketika FCM terhambat serta dukungan notifikasi `app_update`.
- **In-App Update & CI (`MOB-08`)**: Menambahkan `AppUpdateService` + `AppUpdateDialog` dengan verifikasi SHA-256 dan instalasi in-place, release keystore Android, serta penomoran build otomatis di GitHub Actions.
- **Tiketing & Autentikasi (`MOB-02`, `MOB-01`)**: Penambahan fitur edit formulir tiket oleh admin + riwayat audit (`TicketEditFormSheet`, `TicketEditHistoryBanner`), penanda sumber `web`/`mobile`, penanganan sesi re-login (`SessionManager`), dan deaktivasi akun.
