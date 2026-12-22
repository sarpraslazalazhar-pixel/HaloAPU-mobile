# Modul 01 — Autentikasi, Sesi, Biometrik & Manajemen Profil

> **Kode Modul:** `MOB-01`  
> **Cakupan Peran:** User (Pengaju), Admin / Operator / Koordinator / Super Admin  
> **Terakhir Diperbarui:** 2026-12-16  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini mengelola seluruh alur masuk/keluar pengguna, pengikatan perangkat (*Lock Device*), persistensi dan pemulihan sesi secara aman, kunci biometrik aplikasi (`AppLockGate`), pemulihan kata sandi, pengelolaan profil & foto avatar, deaktivasi akun, serta pengaturan admin (termasuk reset Lock Device pengguna).

---

## 2. Daftar Fitur & Perilaku

### 2.1 Login Terpadu, Lock Device & Pemulihan Akun
- **Splash & Bootstrap Sesi (`SplashScreen`)**: Menjalankan pengecekan awal token & rute awal dari `appRouter`.
- **Login (`LoginScreen`, `AuthService`, `AuthRepository`)**:
  - Mendukung login sebagai **User** atau **Admin/Operator** (`is_admin: true/false`) ke `POST /api/login`.
  - Otomatis menyertakan `device_id` permanen (`DeviceService.getDeviceId()` dengan format `AND_<hash>`, `IOS_<hash>`, atau `WEB_<hash>`), `device_name`, dan `fcm_token` (timeout maks 3 detik agar login tidak macet bila Firebase lambat).
  - Menangani HTTP `429` dengan membaca durasi tunggu (`parseRetryAfterSeconds`) dan menampilkan pesan Bahasa Indonesia yang ramah.
  - Menyimpan `auth_token`, `user_data`, dan `user_role` di `SafeSecureStorage`, memperbarui token memori `AttachmentService.setCachedToken(token)`, serta memanggil `SessionManager.instance.notifyLoginSuccess()`.
- **Lupa Sandi & Hubungi Admin**:
  - `ForgotPasswordScreen` (`POST /api/forgot-password`, menerima parameter/query `role=admin` atau `is_admin=true`).
  - `ContactAdminScreen` (`POST /api/contact-admin`) dan `HelpScreen` (dapat diakses publik sebelum login).

### 2.2 Kunci Biometrik (`BiometricService` & `AppLockGate`)
- **Aktivasi Biometrik**: Pengguna dapat mengaktifkan login/kunci biometrik melalui profil atau `AdminSettingsScreen`; kredensial (`email`, `password`, `name`, `role`) disimpan terenkripsi di `SafeSecureStorage`.
- **Sinkronisasi Kredensial Saat Login**: `syncBiometricCredentialsOnLogin` hanya memperbarui kredensial biometrik bila akun dan role cocok; jika akun/role berbeda, fitur biometrik lama dinonaktifkan dan kredensial lama dihapus agar tidak tertimpa diam-diam.
- **Proteksi Layar (`AppLockGate`)**:
  - Mengunci aplikasi saat *cold start* dan ketika aplikasi kembali dari *background* bila biometrik aktif dan terdapat sesi login (`auth_token`).
  - Menyembunyikan konten sensitif di *background* dan menyediakan tombol **Keluar / Ganti Akun** langsung dari layar kunci.
  - Mencegah bentrok dengan proses autentikasi biometrik aktif (`BiometricService.isAuthenticating` / `recentlyFinishedAuth`).

### 2.3 Profil, Crop Avatar, Ganti Sandi, Deaktivasi & Pengaturan Admin
- **Profil (`ProfileScreen`, `EditProfileScreen`, `UserProfileNotifier`)**:
  - Memuat profil awal dari cache `SafeSecureStorage` (`user_data`), lalu menyinkronkan dengan `GET /api/user`.
  - Memperbarui username/nama/no_wa (`PUT /api/user`) dan mengunggah foto profil (`POST /api/user/avatar`) menggunakan `ImagePicker` + `CircularCropScreen`.
  - Menggunakan `userProfileProvider` untuk User dan `adminProfileProvider` untuk Admin.
- **Ganti Sandi (`ChangePasswordScreen`)**: Mengirim permintaan ke `POST /api/user/change-password`.
- **Deaktivasi Akun (`ProfileRepository`)**: Mengirim `POST /api/user/deactivate` dan membersihkan state profil lokal.
- **Pengaturan Admin (`AdminSettingsScreen`)**: Mengakses edit profil admin (`/settings/edit-admin`), toggle biometrik, pengecekan status notifikasi (`NotificationStatusSheet`), pengecekan pembaruan aplikasi (`AppUpdateDialog`), manajemen pengguna/reset perangkat (`/api/admin/users/{id}/reset-device`), serta logout.

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Single-Flight Penanganan HTTP 401 (`SessionManager`)**:
  - `SessionManager.isAuthEndpoint(path)` mengecualikan `/login`, `/forgot-password`, dan `/contact-admin` agar kegagalan kredensial saat login tidak memicu *session expiry*.
  - Untuk endpoint terproteksi, `handleHttpUnauthorized` mencocokkan token pada header `Authorization` dengan `auth_token` tersimpan; jika cocok, `handleSessionExpired` berjalan single-flight (`_isHandlingExpiry`).
  - Mempertahankan pesan khusus `ACCOUNT_INACTIVE` dari server (`extractUnauthorizedMessage`).
- **Pembersihan Sesi & Perlindungan Antrean Offline (`_clearLocalSessionData`, `preserveOwnedOnSessionExpired`, `clearAllForLogout`)**:
  - Saat **logout manual (`markLoggedOut`)**, sistem menghentikan `PushNotificationService.stopRealtimePoller()`, menghapus kunci sesi di `SafeSecureStorage.clearSession()` *(tetap mempertahankan `app_device_hardware_id` & konfigurasi biometrik kecuali dinonaktifkan)*, membersihkan `AttachmentService.clearTokenCache()` & file sementara unduhan, membersihkan `CacheService`, mengosongkan `ticket_drafts`, serta memanggil `PendingTicketService().clearAllForLogout()` untuk menghapus seluruh antrean dan berkas lampiran lokal.
  - Saat **sesi berakhir (`handleSessionExpired` / `forceReLogin` akibat HTTP `401`)**, `ticket_drafts` dan antrean legacy tanpa `ownerKey` tetap dibersihkan, namun antrean tiket offline yang memiliki `ownerKey` (`"$role:$userId"`) **dipertahankan** dengan status `authRequired` agar tidak hilang sebelum pengguna login kembali.
  - Saat login sukses (`AuthService.login`), `PendingTicketService().reconcileForAuthenticatedOwner(ownerKey)` langsung menghapus antrean bila akun yang masuk berbeda pemilik (*multi-user privacy*), atau memulihkan status `authRequired` menjadi `queued` dan memicu auto-sync via `SessionManager.onLoginSuccess` bila akunnya sama.
- **Ketahanan KeyStore (`SafeSecureStorage`)**:
  - Mengonfigurasi `AndroidOptions(resetOnError: false, migrateOnAlgorithmChange: true, migrateWithBackup: true)` dan `IOSOptions(accessibility: KeychainAccessibility.first_unlock)`.
  - Memakai in-memory cache + *single-flight read deduplication* + 2x percobaan dengan timeout 2 detik agar *cold start* atau *resume* tidak gagal membaca token.

---

## 4. Arsitektur Teknis & Pemetaan Kode

### Rute `go_router` (`lib/core/router/app_router.dart`)
| Path | Screen | Akses |
| :--- | :--- | :--- |
| `/splash` | `SplashScreen` | Awal aplikasi |
| `/login` | `LoginScreen` | Publik (redirect ke `/dashboard/{user\|admin}` jika sudah login) |
| `/forgot-password` | `ForgotPasswordScreen` | Publik |
| `/help` | `HelpScreen` | Publik |
| `/contact-admin` | `ContactAdminScreen` | Publik |
| `/profile`, `/profile/edit`, `/profile/change-password` | `ProfileScreen`, `EditProfileScreen`, `ChangePasswordScreen` | Terproteksi |
| `/settings/admin`, `/settings/edit-admin` | `AdminSettingsScreen`, `EditProfileScreen` | Terproteksi (Admin) |

### Services, Repositories, Providers, Models & Widgets
- **Services**: `lib/core/services/auth_service.dart`, `session_manager.dart`, `biometric_service.dart`, `device_service.dart`, `lib/core/storage/secure_storage_helper.dart`.
- **Repositories**: `lib/data/repositories/auth_repository.dart`, `profile_repository.dart`.
- **Providers & Models**: `lib/presentation/profile/providers/user_profile_provider.dart` (`userProfileProvider`, `adminProfileProvider`), `lib/domain/models/user_profile_model.dart` (+ `.freezed.dart`, `.g.dart`).
- **Screens & Widgets**: `lib/presentation/splash/splash_screen.dart`, `lib/presentation/auth/{login_screen,forgot_password_screen}.dart`, `lib/presentation/help/{help_screen,contact_admin_screen}.dart`, `lib/presentation/profile/{profile_screen,edit_profile_screen,change_password_screen}.dart`, `lib/presentation/profile/widgets/circular_crop_screen.dart`, `lib/presentation/settings/admin_settings_screen.dart`, `lib/presentation/widgets/app_lock_gate.dart`.

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Kunci `SafeSecureStorage`**: `auth_token`, `user_data`, `user_role`, `app_device_hardware_id`, `biometric_user_email`, `biometric_user_password`, `biometric_user_name`, `biometric_user_role`.
- **Kunci `SharedPreferences`**: `biometric_enabled`.
- **Izin Android (`AndroidManifest.xml`)**: `USE_BIOMETRIC`, `USE_FINGERPRINT`, `CAMERA`, `READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE` (avatar).
- **Test Terkait**:
  - `test/core/services/auth_service_test.dart`
  - `test/core/services/session_manager_test.dart`
  - `test/core/storage/secure_storage_helper_test.dart`
  - `test/data/repositories/session_401_handling_test.dart`
  - `test/presentation/auth/login_screen_test.dart`
  - `test/presentation/widgets/app_lock_gate_test.dart`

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
| 2026-12-22 | `Feat` | Tambah parsing `role`, `roles`, `permissions` + getter `isOb`/`isObReport`/`isSuperAdminRole` pada `UserProfile`, redirect role `ob` ke `/cleaning/ob`, serta rekonsiliasi & pembersihan `PendingCleaningService` di `SessionManager`/`AuthService`/`AuthRepository`. | `user_profile_model.dart`, `session_manager.dart`, `login_screen.dart` |
| 2026-12-16 | `Fix` | Pertahankan antrean tiket offline berpemilik (`ownerKey`) saat HTTP `401` (`preserveOwnedOnSessionExpired`), rekonsiliasi isolasi multi-akun saat login (`reconcileForAuthenticatedOwner`), dan auto-sync ulang via `SessionManager.onLoginSuccess`, sementara logout manual tetap membersihkan penuh (`clearAllForLogout`). | `session_manager.dart`, `auth_service.dart`, `pending_ticket_service.dart` |
| 2026-12-16 | `Docs` | Dokumentasi awal modul Autentikasi, Sesi, Biometrik & Manajemen Profil mobile berdasarkan codebase aktual. | `docs/modules/01-autentikasi-sesi-dan-profil.md` |
| 2026-11-22 | `Feat` | Tambah `ProfileRepository` + provider untuk deaktivasi akun serta perkuat persistensi sesi re-login & `SafeSecureStorage`. | `3663f32`, `f5dd8d5` / `session_manager.dart` |
| 2026-10-15 | `Feat` | Rilis `v1.0.1` dengan perbaikan persistensi sesi login dan sinkronisasi kredensial biometrik aman. | `3b1f29f` / `auth_service.dart`, `biometric_service.dart` |
