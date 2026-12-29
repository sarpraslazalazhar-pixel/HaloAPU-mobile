# Modul 02 — Tiketing, Lampiran Dokumen, Diskusi & Antrean Offline

> **Kode Modul:** `MOB-02`  
> **Cakupan Peran:** User (Pengaju), Admin / Operator / Koordinator / Super Admin  
> **Terakhir Diperbarui:** 2026-12-17  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini merupakan inti operasional mobile untuk pengajuan tiket dinamis 4 langkah (termasuk draf lokal dan antrean pengiriman saat offline), penjelajahan daftar tiket User/Admin dengan filter offline, pengelolaan siklus hidup tiket, antrean kerja petugas & jam operasional, penyuntingan formulir oleh admin, diskusi & edit komentar, permintaan revisi, serta pengelolaan pemilih, unggahan, preview, dan unduhan lampiran dokumen/gambar secara privat.

---

## 2. Daftar Fitur & Perilaku

### 2.1 Wizard Pengajuan Tiket, Draf & Antrean Offline
- **4 Langkah Pengajuan (`CreateTicketScreen`)**:
  1. **Pilih Layanan**: Mengambil katalog Unit & SubUnit (`GET /api/services` dengan SWR cache `CacheService.servicesKey()`, retensi 30 hari). Backend membundel `form_fields` terurut di dalam setiap `sub_unit`; `TicketService.getServices()` / `TicketRepository.getServices()` langsung menyemaikan cache `form_fields_<subUnitId>` sejak pemuatan awal di login (`main.dart`) maupun dasbor (`TicketService.prewarmOfflineCatalog()`). Saat offline, sub-unit yang belum memiliki cache skema form menampilkan penanda *"Butuh internet untuk mengunduh form pertama kali"*.
  2. **Isi Detail**: Mengambil skema field dari cache `form_fields_<subUnitId>`, fallback ke `form_fields` yang terbawa pada katalog layanan (`TicketService.findEmbeddedFormFields`), atau `GET /api/services/{subUnitId}/fields`. Mengurutkan dan mengevaluasi visibilitas cabang via `DynamicFormHelper` (`orderFieldsTree`, `isFieldVisible` mencakup `_formFields` & `_uploadFields` termasuk `multi_pilih`), serta memvalidasi rentang jadwal dan bentrok aset secara langsung (`BookingScheduleValidator`, `AssetBookingScheduleWidget`). Selama skema formulir belum ter-cache/siap (`!_isSelectedFormReady`) atau gagal dimuat saat offline, tombol lanjut dinonaktifkan (**Memuat Formulir...** / **Formulir Belum Tersedia**), Step 2 menampilkan panduan offline + tombol **Muat Ulang Form**, dan listener `connectivityProvider` otomatis memuat ulang skema ketika koneksi kembali online.
  3. **Lampiran**: Memisahkan field `upload_gambar` (Kamera/Galeri + opsi coretan `ImageDoodleScreen`) dan `upload_file` (bottom sheet **Dokumen & File**, **Kamera**, **Galeri Foto**), serta memvalidasi upload wajib yang visible via `_validateStep3Uploads()`.
  4. **Ulasan & Kirim**: Merangkum pilihan dan kembali memvalidasi `_validateStep2Fields()` & `_validateStep3Uploads()` sebelum mengirim `POST /api/tickets` (dengan `attachments[fieldId][]` dan header `X-Idempotency-Key`) atau menyimpan ke antrean offline, sehingga pengajuan offline tanpa mengisi field wajib terblokir. Validasi error pada `_showError()` memanggil `clearSnackBars()` sebelum menampilkan pesan baru agar umpan balik field berurutan tidak tertutup SnackBar lama.
- **Draf Otomatis (`ticket_drafts`)**: Disimpan ter-debounce 350 ms ke Hive box `ticket_drafts` termasuk daftar path lampiran agar pengisian dapat dilanjutkan setelah keluar layar (tidak menimpa draf ketika membuka form dalam mode *Edit di Form* untuk tiket antrean).
- **Antrean Offline Persisten (`PendingTicketService`, `PendingTicketItem`)**:
  - Jika perangkat offline, gagal jaringan/timeout, HTTP `5xx`, atau sesi `401` saat submit, `enqueueTicket(...)` menyimpan model terstruktur `PendingTicketItem` (`queueId`, `ownerKey`, status `queued`/`syncing`/`failed`/`authRequired`, `retryCount`, `lastError`, `fieldLabels`) ke Hive box `pending_tickets`.
  - **Persistensi Lampiran Lokal (`offline_queue/<queueId>/`)**: Seluruh lampiran gambar dan dokumen disalin lewat byte ke `<appSupportDir>/offline_queue/<queueId>/` agar tetap aman diunggah meskipun file sementara sistem dibersihkan atau aplikasi ditutup paksa.
  - **Tampilan & Aksi Pengguna (`PendingTicketQueueSection`, `PendingTicketQueueSheet`)**: Tiket antrean ditampilkan langsung di atas daftar tiket tab *Semua Tiket* (User) dan tab *Tiket Saya* (Admin) serta dapat dibuka dari tombol **Lihat** pada `OfflineBanner`. Pengguna dapat memantau status, melihat alasan error `422`, menekan **Kirim Ulang** / **Kirim Semua**, **Edit di Form** (`CreateTicketScreen(initialPendingTicket: item)`), atau **Hapus** beserta pembersihan berkas lokal.
  - **Auto-Sync Multi-Trigger & Perlindungan Data**: Pengiriman ulang dipicu saat koneksi pulih (`onConnectivityChanged`), aplikasi kembali ke foreground (`AppLifecycleState.resumed`), login ulang akun yang sama (`SessionManager.onLoginSuccess`), timer foreground `45` detik selama online & ada antrean `queued`, maupun tombol manual. Respons `400`/`403`/`404`/`422` mengubah status ke `failed` + `lastError` tanpa menghapus item; `401` mengubah ke `authRequired` tanpa menghapus item. Header `X-Idempotency-Key: <queueId>` mencegah duplikasi tiket apabila respons HTTP putus setelah server menyimpan tiket.

### 2.2 Daftar & Detail Tiket User maupun Admin
- **Daftar Tiket (`UserTicketListScreen`, `AdminTicketListScreen`)**:
  - User mendukung tab `semua` dan `peminjaman_fasilitas` (dengan filter `facility_type`: `semua`/`alat`/`monitor` dan `facility_stage`: `aktif`/`riwayat`/`semua`).
  - Admin mendukung tab `masuk`, `saya_ajukan`, dan `peminjaman_alat` (beserta `loan_stage`: `aktif`, `menunggu_konfirmasi`, `menunggu_diserahkan`, `sedang_dipinjam`, `dikembalikan`, `semua` serta badge hitung).
  - Mendukung pencarian/filter lokal saat offline melalui `TicketOfflineFilter` serta penanda asal tiket `source` (`web` / `mobile`).
- **Detail Tiket (`UserTicketDetailScreen`, `AdminTicketDetailScreen`)**:
  - Menampilkan detail formulir, `TicketSlaCard`, `TicketStatusTimeline`, `TicketWorkHoursNotice`, riwayat edit formulir (`TicketEditHistoryBanner`), daftar lampiran, serta tab diskusi/chat.
  - **Aksi Admin**: Ubah status (`POST /api/tickets/{id}/status` melalui `_showStatusConfirmDialog` yang mendukung catatan opsional + hingga 3 lampiran Kamera/Galeri/Dokumen), ubah prioritas (`PATCH /api/tickets/{id}/priority`), tugaskan operator (`POST /api/tickets/{id}/assign`), antre/aktifkan tiket (`enqueue`, `activate-from-queue`), lanjutkan kerja di luar jam operasional (`POST /api/tickets/{id}/resume-work`), dan edit formulir tiket dengan alasan wajib (`TicketEditFormSheet`, `PATCH /api/tickets/{id}/form`).
  - **Aksi User**: Batalkan tiket (`PATCH /api/tickets/{id}/cancel`), terima hasil (`POST /api/tickets/{id}/accept`), ajukan revisi dengan alasan & hingga 3 lampiran foto/dokumen (`RevisionRequestSheet`, `POST /api/tickets/{id}/revision`), serta beri rating CSAT.
  - **Diskusi & Edit Komentar**: Kirim balasan teks dan/atau hingga 3 lampiran (`POST /api/tickets/{id}/reply`, placeholder `[Lampiran]`/`[Lampiran Tiket]` disembunyikan oleh `ChatBubble` bila ada file), coret foto sebelum kirim (`ImageDoodleScreen`), serta edit komentar milik sendiri selama tiket belum tutup (`EditCommentSheet`, `PATCH /api/tickets/{id}/reply/{logId}`).

### 2.3 Manajemen Lampiran Dokumen & Gambar (`AttachmentService`)
- **Format & Batas Upload**:
  - **Maksimal 3 file** per field/aksi/balasan, **maksimal 3 MB** (`3 * 1024 * 1024` byte) per file.
  - **Dokumen & Gambar Diizinkan**: `jpg`, `jpeg`, `png`, `webp`, `pdf`, `doc`, `docx`, `xls`, `xlsx`, `ppt`, `pptx`, `csv`, `rtf`, `odt`, `ods`, `odp`, `zip`.
  - **Gambar Saja (`upload_gambar`)**: `jpg`, `jpeg`, `png`, `webp`.
- **Pemilih Dokumen Lintas Provider Android (`AttachmentService.pickDocumentFiles`)**:
  - Memakai `FilePicker.pickFiles(type: FileType.any, allowMultiple: maxSelectable > 1, withData: kIsWeb)` agar Android tidak menyembunyikan atau menonaktifkan file PDF/Office melalui filter `Intent.EXTRA_MIME_TYPES`, lalu memvalidasi ekstensi (`isAllowedExtension`) dan ukuran di sisi Dart dengan pesan error Bahasa Indonesia.
  - Mengutamakan path file asli `XFile(pf.path!)` sebelum fallback `XFile.fromData(pf.bytes!, path: fallbackName, name: fallbackName)` agar `cross_file` pada `dart:io` tidak menghilangkan nama/ekstensi file maupun path draf/offline.
- **MIME Resmi & Multipart Timeout (`createMultipartFile`, `TicketService`, `TicketRepository`)**:
  - Memetakan ekstensi dokumen/OOXML resmi lebih dulu (`resolveUploadMimeType`) agar `.docx`/`.xlsx`/`.pptx` tidak terkirim sebagai `application/octet-stream` atau `application/zip`, serta menjaga ekstensi dokumen asli pada `normalizeUploadFileName`.
  - Semua endpoint upload multipart memakai timeout `NetworkResilience.uploadSendTimeout` (60 detik) dan `uploadReceiveTimeout` (45 detik).
- **Preview, Tampilan & Unduhan Privat (`AuthAttachmentImage`, `AttachmentService.downloadAndOpenFile`)**:
  - `AttachmentService.fileVisual()` menampilkan ikon, warna, dan badge khusus tipe berkas (`PDF`, `DOC`, `XLS`, `PPT`, `CSV`, `ZIP`, `IMG`, `FILE`) di wizard, preview balasan, dialog status admin, kartu lampiran, dan `ChatBubble`.
  - Gambar dibuka in-app dengan zoom/preview via `AuthAttachmentImage` + `fetchPrivateImage` (Bearer hanya ke `ApiConfig.isTrustedOrigin`, tanpa mengikuti redirect), sementara dokumen diunduh dengan dialog progres (`Dio.download`) ke direktori sementara lalu dibuka via `OpenFilex.open()` dan dilacak untuk dihapus saat logout (`clearDownloadedTempFiles`).

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Persistensi Lampiran Offline & Isolasi Pemilik**: `PendingTicketService.enqueueTicket()` menyalin byte lampiran ke `<appSupportDir>/offline_queue/<queueId>/` (`PendingAttachmentEntry`) dan mencatat `ownerKey` agar antrean tidak bocor lintas akun dan tidak hilang bila cache sementara OS terhapus. Item `failed`/`authRequired` tetap disimpan agar dapat diperbaiki lewat `CreateTicketScreen(initialPendingTicket: ...)`.
- **Akses Lampiran Privat**: Semua path relatif atau `/storage/...` dinormalisasi ke `${ApiConfig.baseUrl}/attachments/serve?path=...` sehingga tidak mengakses storage publik tanpa autentikasi Bearer.
- **Status Terminal Tiket**: Tiket berstatus `solve`/`selesai`/`reject`/`dibatalkan` menutup input balasan dan aksi edit komentar.

---

## 4. Arsitektur Teknis & Pemetaan Kode

### Rute `go_router` (`lib/core/router/app_router.dart`)
| Path | Screen | Keterangan |
| :--- | :--- | :--- |
| `/tickets`, `/tickets/user` | `UserTicketListScreen` | Mendukung `extra` atau query `filter` |
| `/tickets/admin` | `AdminTicketListScreen` | Mendukung `filter` dan query `tab` |
| `/tickets/create` | `CreateTicketScreen` | Wizard 4 langkah + draf, antrean offline, & mode edit `PendingTicketItem` (`state.extra`) |
| `/tickets/detail`, `/tickets/user/detail` | `UserTicketDetailScreen` | Menerima `TicketModel` lewat `state.extra` |
| `/tickets/admin/detail` | `AdminTicketDetailScreen` | Menerima `TicketModel` lewat `state.extra` |

### Services, Repositories, Providers, Models & Widgets
- **Services & Utils**: `lib/core/services/ticket_service.dart`, `attachment_service.dart`, `pending_ticket_service.dart`, `lib/core/utils/{dynamic_form_helper,ticket_offline_filter,booking_schedule_validator}.dart`.
- **Repositories & Providers**: `lib/data/repositories/ticket_repository.dart`, `lib/presentation/tickets/providers/{user_ticket_provider,admin_ticket_provider}.dart`.
- **Models**: `lib/domain/models/ticket_model.dart` (+ `.freezed.dart`, `.g.dart`), `pending_ticket_model.dart`, `ticket_edit_history_model.dart`.
- **Screens & Widgets**: `lib/presentation/tickets/{create_ticket_screen,user_ticket_list_screen,admin_ticket_list_screen,user_ticket_detail_screen,admin_ticket_detail_screen}.dart`, `lib/presentation/tickets/widgets/{pending_ticket_queue_section,chat_bubble,edit_comment_sheet,revision_request_sheet,ticket_card,ticket_edit_form_sheet,ticket_edit_history_banner,ticket_sla_card,ticket_status_timeline,ticket_work_hours_notice}.dart`, `lib/presentation/widgets/{auth_attachment_image,image_doodle_screen}.dart`.

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Hive Boxes & Storage Lokal**: `ticket_drafts` (draf formulir & path lampiran), `pending_tickets` (antrean `PendingTicketItem`), direktori `<appSupportDir>/offline_queue/<queueId>/` (salinan berkas lampiran offline), dan `api_cache` (`services`, `form_fields_*`, `ticket_list_*`, `ticket_detail_*`).
- **Izin Android**: `CAMERA`, `READ_MEDIA_IMAGES`, `READ_EXTERNAL_STORAGE` (maxSdk 32).
- **Test Terkait**:
  - `test/core/services/attachment_service_test.dart`
  - `test/core/services/pending_ticket_service_test.dart`
  - `test/core/services/offline_resilience_test.dart`
  - `test/core/services/ticket_service_test.dart`
  - `test/core/utils/dynamic_form_helper_test.dart`
  - `test/domain/models/ticket_model_summary_test.dart`
  - `test/domain/models/ticket_source_test.dart`
  - `test/presentation/tickets/chat_bubble_edit_test.dart`
  - `test/presentation/tickets/create_ticket_offline_form_guard_test.dart`
  - `test/presentation/tickets/widgets/pending_ticket_queue_section_test.dart`
  - `test/presentation/tickets/widgets/revision_request_sheet_test.dart`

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
| 2026-12-29 | `Fix` | Urutkan chat/riwayat tiket secara kronologis (`TicketReply.sortChronologically`: terlama di atas, terbaru di bawah seperti WhatsApp) dan perbaiki bug balasan baru admin lompat ke atas. Tambahkan auto-scroll ke pesan terbaru menggunakan `NestedScrollViewState` (`innerController`/`outerController`) saat tiket pertama kali dibuka, saat mengirim pesan, saat keyboard aktif, dan saat polling menerima pesan baru ketika posisi dekat bawah. | `ticket_model.dart`, `admin_ticket_detail_screen.dart`, `user_ticket_detail_screen.dart`, `chat_bubble_edit_test.dart` |
| 2026-12-17 | `Fix` | Bundling otomatis skema `form_fields` pada respons `GET /api/services` (`seedEmbeddedFormFieldsCache` + prewarm pasca-login di `main.dart`), tambah badge sub-unit tanpa cache di Step 1, blokir lanjut/submit offline jika skema formulir belum ter-cache (`_isSelectedFormReady`, tombol nonaktif **Formulir Belum Tersedia**), re-validasi wajib & upload wajib di `_submitTicket()`, auto-reload form saat online kembali, serta bersihkan SnackBar error beruntun (`clearSnackBars`). | `ticket_service.dart`, `ticket_repository.dart`, `main.dart`, `create_ticket_screen.dart`, `connectivity_provider.dart`, `create_ticket_offline_form_guard_test.dart` |
| 2026-12-16 | `Feat` | Overhaul Antrean Tiket Offline end-to-end: model `PendingTicketItem`, persistensi file lampiran ke `offline_queue/`, tampilan antrean & kelola (`PendingTicketQueueSection`), mode edit antrean di `CreateTicketScreen`, pre-warm katalog & form dinamis (`prewarmOfflineCatalog`), auto-sync multi-trigger, dan header `X-Idempotency-Key`. | `pending_ticket_model.dart`, `pending_ticket_service.dart`, `pending_ticket_queue_section.dart`, `create_ticket_screen.dart` |
| 2026-12-16 | `Fix` | Perbaiki picker dokumen Android (`FileType.any` via `AttachmentService.pickDocumentFiles`), dukung format PDF/Word/Excel/PPT/CSV/RTF/ODF/ZIP, perbaiki hilangnya nama file pada `XFile.fromData`, tambah tombol Dokumen di dialog status admin, dan perkuat ikon/preview lampiran. | `attachment_service.dart`, `create_ticket_screen.dart`, `admin_ticket_detail_screen.dart`, `user_ticket_detail_screen.dart` |
| 2026-12-11 | `Feat` | Perkuat ketahanan offline (`PendingTicketService` & cache detail/daftar tiket) dan validasi sinyal lemah. | `1df42a1` / `pending_ticket_service.dart`, `ticket_service.dart` |
| 2026-11-26 | `Feat` | Tambah dukungan edit komentar (`EditCommentSheet`), penanda jeda jam kerja (`TicketWorkHoursNotice`), dan perbaikan form cabang `multi_pilih`. | `4b9b714` / `chat_bubble.dart`, `dynamic_form_helper.dart` |
| 2026-11-18 | `Feat` | Tambah edit formulir tiket oleh admin + riwayat audit (`TicketEditFormSheet`) serta pelacakan sumber `web`/`mobile`. | `296dd6b`, `5855d4f` / `ticket_model.dart` |
