# Modul 09 — Jadwal & Monitoring Kebersihan OB

> **Kode Modul:** `MOB-09`  
> **Cakupan Peran:** `akses-checklist-kebersihan` atau legacy `ob` (Checklist OB + akses penuh Dashboard Admin sesuai `units`/`sub_units`), `ob_report` / `akses-kelola-kebersihan` / `superadmin` (Monitoring OB), `Admin` non-OB (Scan QR Read-Only)  
> **Terakhir Diperbarui:** 2026-12-22  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini menyediakan antarmuka mobile **Jadwal & Monitoring Kebersihan OB** berbasis QR Code UUID yang terhubung dengan `/api/admin/cleaning/*`. Mendukung mode checklist khusus `ob` dengan foto bukti kamera-only terkompresi WebP dan antrean offline, bottom sheet read-only untuk Admin non-OB, serta monitoring harian untuk `ob_report` / `superadmin`.

---

## 2. Daftar Fitur & Layar

- **Dashboard OB (`ObDashboardScreen`, `/cleaning/ob`)**: dibuka lewat pintasan **Jadwal Kebersihan Saya** pada Dashboard Admin bagi akun yang memiliki izin `akses-checklist-kebersihan` (atau legacy role `ob`); tidak lagi mengalihkan login/splash secara paksa sehingga petugas OB tetap memakai Dashboard Admin normal (tiket, reservasi, peminjaman alat). Menampilkan AppBar kembali, profil, `OfflineBanner`, indikator antrean offline kebersihan, CTA **Scan QR Area**, KPI harian, daftar jadwal hari ini, dan pintasan Lapor Kerusakan.
- **Scanner QR (`CleaningQrScannerScreen`, `/cleaning/scan`)**: menggunakan `mobile_scanner ^7.5.1` (`BarcodeFormat.qrCode`, `DetectionSpeed.noDuplicates`), toggle flash/kamera, validasi UUID murni atau prefix `haloapu-cleaning:<uuid>`, serta penanganan izin kamera ditolak.
  - Respons `mode: 'checklist'` → membuka `CleaningChecklistScreen`.
  - Respons `mode: 'readonly'` → membuka `CleaningRoomInfoSheet`.
- **Checklist Kebersihan (`CleaningChecklistScreen`, `/cleaning/checklist`)**: menampilkan hierarki ruangan, jendela jadwal, timer berjalan `HH:MM:SS` dari `scanned_at`, checkbox tugas yang mencatat `checked_at` (`YYYY-MM-DD HH:MM:SS` `Asia/Jakarta`), foto bukti **camera-only** terkompresi WebP (`<= 1280px`, kualitas `72%`, maks. sesuai jumlah tugas, `0` foto diizinkan), catatan, pintasan **Laporkan Kerusakan Ruangan** menuju `CreateTicketScreen` dengan `initialLocationNote`, serta fallback otomatis ke antrean offline saat koneksi terputus / timeout / 5xx.
- **Bottom Sheet Info Ruangan (`CleaningRoomInfoSheet`)**: read-only untuk `Admin` non-OB, `ob_report`, dan `superadmin` (keterangan ruangan, sub-area, status terakhir, durasi, foto via `AuthAttachmentImage` + `showAuthImagePreview`, tanpa tombol submit checklist).
- **Monitoring OB (`CleaningMonitorScreen`, `/cleaning/monitor`)**: khusus `ob_report` & `superadmin` dengan pemilih tanggal, filter status/pencarian, KPI, detail checklist, dan galeri foto privat.
- **Integrasi Dashboard Admin (`AdminDashboardScreen`)**: kartu **Scan Tugas OB** menggantikan posisi kartu `Notifikasi` pada grid 2×2 **Aksi Cepat** (ikon notifikasi tetap ada di header), pintasan **Jadwal Kebersihan Saya** untuk akun dengan `canChecklistCleaning`, serta pintasan **Monitoring Kebersihan OB** khusus `isObReport`/`superadmin`.

---

## 3. Penyimpanan Offline, Foto & Keamanan

- **Foto Bukti (`CleaningPhotoService`)**: memakai `ImagePicker(source: ImageSource.camera)` tanpa opsi galeri, menghitung dimensi proporsional `computeResizeBounds` (`maxSide = 1280`, tidak upscale), mengompresi via `flutter_image_compress` ke WebP kualitas `72%`, dan menghapus file kamera mentah setelah kompresi.
- **Antrean Offline (`PendingCleaningService`)**: Hive box `pending_cleaning_logs` dan direktori `<appSupport>/cleaning_offline_queue/<clientSubmissionId>/`, isolasi `ownerKey`, idempotency `client_submission_id`, recovery state `syncing`, penanganan `401` (`authRequired`) dan `422` (`failed`), serta sinkronisasi dengan `SessionManager`, `AuthService`, `AuthRepository`, dan `main.dart`.
- **URL Lampiran Privat (`AttachmentService.resolveAttachmentUrl`)**: mempertahankan endpoint `/api/admin/cleaning/attachments/{id}` tanpa mengonversinya menjadi `/attachments/serve`.
- **Role Parsing (`UserProfile`, `UserProfileNotifier`)**: menambahkan field opsional `role`, `roles`, `permissions` beserta getter `canChecklistCleaning`, `isOb`, `isObReport`, `isSuperAdminRole` (backward compatible dengan cache lama).

---

## 4. Berkas Utama

- **Model**: `lib/domain/models/cleaning/{cleaning_area_model,cleaning_task_model,cleaning_schedule_model,cleaning_log_model,cleaning_monitor_model,pending_cleaning_model}.dart`, `lib/domain/models/user_profile_model.dart`.
- **Service & Repository**: `lib/core/services/{cleaning_photo_service,pending_cleaning_service}.dart`, `lib/data/repositories/cleaning_repository.dart`.
- **Provider & Screen**: `lib/presentation/cleaning/providers/cleaning_provider.dart`, `lib/presentation/cleaning/{ob_dashboard_screen,cleaning_qr_scanner_screen,cleaning_checklist_screen,cleaning_room_info_sheet,cleaning_monitor_screen}.dart`.
- **Integrasi**: `app_router.dart`, `login_screen.dart`, `splash_screen.dart`, `admin_dashboard_screen.dart`, `create_ticket_screen.dart`, `session_manager.dart`, `main.dart`, `ios/Runner/Info.plist`.

---

## 5. Pengujian Terkait

- `test/cleaning_models_test.dart`
- `test/cleaning_photo_service_test.dart`
- `test/pending_cleaning_service_test.dart`
- `test/cleaning_widgets_test.dart`

---

## 6. Riwayat Perubahan & Perbaikan

| Tanggal | Tipe | Ringkasan Perubahan & Perbaikan | Referensi |
| :--- | :--- | :--- | :--- |
| 2026-12-29 | `Refactor` | Hapus kartu unggah foto kamera dari `CleaningChecklistScreen` sehingga penyelesaian tugas OB cukup checklist + catatan opsional (tanpa membebani storage harian), dan sembunyikan label `0 foto` pada `CleaningMonitorScreen`. | `cleaning_checklist_screen.dart`, `cleaning_monitor_screen.dart`, `cleaning_widgets_test.dart` |
| 2026-12-22 | `Fix` | Hapus redirect wajib role `ob` ke `/cleaning/ob` agar petugas dengan izin `akses-checklist-kebersihan` menggunakan **Dashboard Admin** normal seperti admin GA lainnya; tambahkan getter `canChecklistCleaning` berbasis permission, pintasan **Jadwal Kebersihan Saya** di `AdminDashboardScreen`, dan AppBar kembali pada `ObDashboardScreen`. | `user_profile_model.dart`, `admin_dashboard_screen.dart`, `app_router.dart`, `ob_dashboard_screen.dart` |
| 2026-12-22 | `Feat` | Rilis modul Jadwal & Monitoring Kebersihan OB Mobile (role parsing `UserProfile`, QR scanner `mobile_scanner`, checklist kamera-only WebP `<=1280px`, antrean offline `PendingCleaningService`, bottom sheet read-only Admin, Monitoring OB, dan pintasan `initialLocationNote` ke `CreateTicketScreen`). | `cleaning_*`, `app_router.dart`, `admin_dashboard_screen.dart` |
