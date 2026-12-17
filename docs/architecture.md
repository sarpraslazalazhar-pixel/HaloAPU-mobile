# Arsitektur Sistem Halo APU Mobile

> **Terakhir Diperbarui:** 2026-12-16  
> **Lingkup:** Aplikasi Flutter Android/iOS (User & Admin/Operator), Integrasi Laravel Sanctum API, Penyimpanan Lokal Offline, FCM + Native Android WorkManager, dan Pipeline Build CI/CD

---

## 1. Stack Teknologi Aktual

Mengacu pada `pubspec.yaml` dan `android/app/build.gradle.kts`:

| Lapisan | Teknologi & Versi | Peran Utama |
| :--- | :--- | :--- |
| **Framework & SDK** | Flutter (`3.47.7` pada CI), Dart SDK `>=3.8.0 <4.0.0` | UI lintas platform Android & iOS |
| **State & Routing** | `flutter_riverpod ^2.4.9`, `go_router ^12.1.1` | State management (`StateNotifierProvider`, `Provider`) dan routing deklaratif reaktif ke `SessionManager` |
| **Jaringan & HTTP** | `dio ^5.11.0`, `http ^1.6.0`, `http_parser ^4.1.2`, `pretty_dio_logger ^1.4.0` | Klien REST API Sanctum, upload multipart dokumen/gambar, unduhan gambar privat & installer APK |
| **Model & Serialisasi** | `freezed_annotation ^3.1.0`, `json_annotation ^4.12.0`, `freezed`, `json_serializable`, `build_runner` | Model immutable (`TicketModel`, `UserProfileModel`, `NotificationModel`, `RatingModel`) + parsing defensif `safeFromJson` |
| **Penyimpanan Lokal** | `hive ^2.2.3`, `hive_flutter ^1.1.0`, `shared_preferences ^2.5.5`, `flutter_secure_storage ^10.3.1` | Cache respons SWR (`api_cache`), draf tiket (`ticket_drafts`), antrean offline (`pending_tickets`), token & kredensial biometrik terenkripsi |
| **Notifikasi & Worker** | `firebase_core ^4.12.1`, `firebase_messaging ^16.4.3`, `flutter_local_notifications ^22.2.0`, Android `work-runtime-ktx:2.9.1` | Push notification FCM, notifikasi lokal prioritas tinggi, serta worker polling background native Android |
| **Media, Dokumen & Auth** | `file_picker ^11.0.3`, `image_picker ^1.2.3`, `mime ^2.0.0`, `open_filex ^4.7.0`, `local_auth ^3.0.2`, `cached_network_image ^3.4.1` | Pemilihan & validasi dokumen/foto, pembukaan file eksternal & APK installer, autentikasi biometrik OS |
| **Utilitas & Platform** | `connectivity_plus 6.1.1`, `internet_connection_checker_plus ^3.1.1`, `device_info_plus 10.1.2`, `package_info_plus ^9.0.1`, `crypto ^3.0.8`, `intl ^0.20.3`, `lottie ^3.5.1`, `google_fonts ^6.1.0`, `url_launcher ^6.3.2` | Deteksi konektivitas, identitas perangkat (*Lock Device*), verifikasi SHA-256 APK, format tanggal Indonesia, animasi & tipografi |

---

## 2. Arsitektur Lapisan (`lib/`) & Navigasi (`go_router`)

Aplikasi menerapkan pemisahan empat lapis di bawah `lib/`:

1. **`lib/core/` (Infrastruktur & Lintas Fitur)**:
   - `config/`: `AppFlavor` & `FlavorConfig` (`staging` vs `production`), `ApiConfig`.
   - `theme/`: `AppTheme` (desain token terpusat: warna brand seperti `oceanWater`, `brilliantBlue`, `lightBg`, tipografi, dan tema Material).
   - `router/`: `appRouter` (`GoRouter` dengan `rootNavigatorKey`, `refreshListenable: SessionManager.instance`, redirect berbasis token `SafeSecureStorage`, dan transisi `_fadeSlidePage`).
   - `services/`: `AuthService`, `TicketService`, `AttachmentService`, `PushNotificationService`, `AppUpdateService`, `SessionManager`, `BiometricService`, `CacheService`, `PendingTicketService`, `PermissionService`, `DeviceService`.
   - `providers/` & `storage/` & `utils/`: `connectivityProvider` / `networkQualityProvider` / `pendingTicketCountProvider`, `SafeSecureStorage`, `DynamicFormHelper`, `BookingScheduleValidator`, `TicketOfflineFilter`, `DateFormatter`.
2. **`lib/data/` (Akses API & Repositori)**:
   - `api/`: `ApiClient` (injeksi otomatis Bearer token, mapper pesan error global HTTP `400`/`401`/`403`/`404`/`429`/`500`, `PrettyDioLogger` pada debug) dan `NetworkResilience` (fast-fail offline, retry otomatis GET, deteksi sinyal lambat).
   - `repositories/`: `AuthRepository`, `TicketRepository`, `DashboardRepository`, `MonitorRepository`, `CsatRepository`, `RatingRepository`, `NotificationRepository`, `ProfileRepository`, `PrayerRepository`, `DzikirRepository`, `QuranRepository`.
3. **`lib/domain/models/` (Kontrak Data)**:
   - Model Freezed (`ticket_model.dart`, `user_profile_model.dart`, `notification_model.dart`, `rating_model.dart`) dan model Dart murni (`app_release_model.dart`, `csat_model.dart`, `monitor_asset_model.dart`, `monitor_calendar_model.dart`, `ticket_edit_history_model.dart`, serta model `ibadah/*`).
4. **`lib/presentation/` (Layar, Provider UI & Widget)**:
   - Terorganisasi per fitur: `splash/`, `auth/`, `dashboard/`, `tickets/`, `notifications/`, `profile/`, `ratings/`, `settings/`, `help/`, `ibadah/`, dan komponen bersama di `widgets/`.

---

## 3. Arsitektur Keamanan, Sesi & Lampiran Privat

- **Penyimpanan Kredensial (`SafeSecureStorage`)**: Menyimpan `auth_token`, `user_data`, `user_role`, dan kredensial biometrik (`biometric_*`) di `flutter_secure_storage` dengan retry aman serta pembersihan menyeluruh saat sesi berakhir.
- **Siklus Sesi Single-Flight (`SessionManager`)**:
  - Setiap respons `401` di luar endpoint publik (`/login`, `/forgot-password`, `/contact-admin`) dibandingkan token-nya terhadap token sesi aktif (`handleHttpUnauthorized`).
  - Transisi expiry berjalan *single-flight* (`_isHandlingExpiry`), menghentikan `PushNotificationService.stopRealtimePoller()`, menghapus token, cache `CacheService`, temp file lampiran, `ticket_drafts`, serta `pending_tickets`, me-reset semua Riverpod provider (`onInvalidateProviders`), lalu mengarahkan ke `/login` dan me-reset `AppLockGate`.
- **Biometric App Lock (`BiometricService` & `AppLockGate`)**: Membungkus `MaterialApp.router` builder untuk mengunci aplikasi saat *cold start* maupun transisi latar belakang bila fitur biometrik diaktifkan oleh pengguna.
- **Proteksi Origin & Lampiran Privat (`ApiConfig`, `AttachmentService`, `AuthAttachmentImage`)**:
  - `ApiConfig.isTrustedOrigin(uri)` memastikan header `Authorization: Bearer ...` **hanya** dikirim ke origin HTTPS milik `ApiConfig.baseUrl` (tidak mengikuti redirect lintas domain).
  - Semua URL `/storage/` atau path relatif lampiran diselesaikan ke endpoint terautentikasi `/api/attachments/serve?path=...`, dan file sementara unduhan di `getTemporaryDirectory()` dilacak untuk dihapus saat logout (`clearDownloadedTempFiles()`).

---

## 4. Arsitektur Offline-First & Ketahanan Jaringan

1. **Deteksi Konektivitas & Sinyal Lemah (`connectivityProvider` + `NetworkResilience`)**:
   - Memantau status online/offline melalui `connectivity_plus` serta menandai kondisi sinyal lambat (`NetworkQuality.slow`) bila latensi permintaan melewati ambang `4000 ms`.
   - Saat offline, request non-bypass langsung gagal cepat (`fast-fail`) tanpa menunggu timeout panjang agar UI tidak membeku.
2. **Cache SWR Lokal (`CacheService` & `DashboardRepository`)**:
   - Menyimpan respons JSON di Hive box `api_cache` dengan TTL segar masing-masing fitur (mis. 120–300 detik) dan retensi offline hingga **7 hari** (atau **30 hari** untuk katalog layanan & data ibadah), dibatasi maksimal **250 entri** agar penyimpanan perangkat tetap ringan.
3. **Draf & Antrean Pengiriman Tiket Offline (`CreateTicketScreen` + `PendingTicketService`)**:
   - Formulir pengajuan tiket disimpan otomatis ke box `ticket_drafts` saat pengguna mengetik/memilih lampiran.
   - Jika tiket dikirim saat offline atau gagal karena gangguan jaringan/timeout/5xx, payload disimpan ke box `pending_tickets` dan otomatis disinkronkan oleh `ConnectivityNotifier` begitu perangkat kembali online.
4. **Fallback Notifikasi Native Android (`HaloApuNotificationWorker.kt`)**:
   - Ketika FCM terhambat pembatasan baterai OEM, WorkManager native Android melakukan polling terjadwal ke endpoint notifikasi memakai token terenkripsi AndroidKeyStore (`SecureWorkerStore.kt`) dengan deduplikasi 3 arah agar notifikasi tidak ganda.

---

## 5. Peta Relasi Antar 8 Modul (`MOB-01` s.d. `MOB-08`)

```mermaid
flowchart LR
    MOB01["MOB-01 Auth, Sesi & Biometrik"] --> MOB02["MOB-02 Tiketing, Lampiran & Offline"]
    MOB01 --> MOB04["MOB-04 Dasbor & CSAT"]
    MOB01 --> MOB05["MOB-05 Notifikasi, FCM & Worker"]
    MOB02 --> MOB03["MOB-03 Monitor, Booking & Alat"]
    MOB04 --> MOB02
    MOB04 --> MOB03
    MOB04 --> MOB06["MOB-06 Fitur Ibadah"]
    MOB05 --> MOB02
    MOB05 --> MOB08["MOB-08 Flavor, Update & Rilis"]
    MOB07["MOB-07 Offline, Cache & UI Inti"] --> MOB01
    MOB07 --> MOB02
    MOB07 --> MOB03
    MOB07 --> MOB04
    MOB07 --> MOB05
    MOB07 --> MOB06
    MOB08 --> MOB01
```

| Kode | Nama Modul | Dokumen |
| :--- | :--- | :--- |
| `MOB-01` | Autentikasi, Sesi, Biometrik & Manajemen Profil | [01-autentikasi-sesi-dan-profil.md](modules/01-autentikasi-sesi-dan-profil.md) |
| `MOB-02` | Tiketing, Lampiran Dokumen, Diskusi & Antrean Offline | [02-tiketing-lampiran-dan-offline.md](modules/02-tiketing-lampiran-dan-offline.md) |
| `MOB-03` | Live Monitor, Booking Ruangan/Kendaraan & Peminjaman Alat | [03-monitor-booking-dan-peminjaman-alat.md](modules/03-monitor-booking-dan-peminjaman-alat.md) |
| `MOB-04` | Dasbor Operasional User/Admin & Rating CSAT | [04-dasbor-dan-csat.md](modules/04-dasbor-dan-csat.md) |
| `MOB-05` | Notifikasi In-App, FCM & Background Worker Android | [05-notifikasi-fcm-dan-worker.md](modules/05-notifikasi-fcm-dan-worker.md) |
| `MOB-06` | Fitur Ibadah (Jadwal Shalat, Dzikir & Al-Qur'an Digital) | [06-fitur-ibadah.md](modules/06-fitur-ibadah.md) |
| `MOB-07` | Ketahanan Jaringan, Cache Offline, Navigasi & UI Inti | [07-offline-cache-dan-ui-inti.md](modules/07-offline-cache-dan-ui-inti.md) |
| `MOB-08` | Flavor Aplikasi, In-App Update SHA-256 & Pipeline Rilis | [08-flavor-update-dan-rilis.md](modules/08-flavor-update-dan-rilis.md) |

---

## 6. Struktur Direktori Utama

- `lib/core/` — Konfigurasi flavor/API (`config/`), tema (`theme/`), router (`router/`), provider konektivitas (`providers/`), secure storage (`storage/`), utilitas (`utils/`), dan layanan inti (`services/`).
- `lib/data/` — Konfigurasi Dio & resilience (`api/`) serta 11 repository domain (`repositories/`).
- `lib/domain/models/` — Model data Freezed & Dart murni termasuk subdirektori `ibadah/`.
- `lib/presentation/` — Seluruh screen, provider UI, dan widget (`splash/`, `auth/`, `dashboard/`, `tickets/`, `notifications/`, `profile/`, `ratings/`, `settings/`, `help/`, `ibadah/`, `widgets/`).
- `android/app/src/main/kotlin/id/haloapu/mobile/` — Integrasi native Android (`MainActivity.kt`, `HaloApuNotificationWorker.kt`, `SecureWorkerStore.kt`) + konfigurasi flavor di `android/app/src/{staging,production}/`.
- `assets/` — Aset gambar (`assets/images/`) dan dataset JSON offline dzikir (`assets/data/dzikir_yazid_jawas.json`).
- `test/` — Suite pengujian unit & widget Flutter.
- `.github/workflows/build.yml` — Pipeline CI/CD build APK/AAB/IPA, verifikasi signing, kalkulasi SHA-256, dan publikasi rilis.
- `docs/` — Dokumentasi aplikasi terpusat (`README.md`, `architecture.md`, `CHANGELOG.md`, `build-and-release.md`, `modules/`, `releases/`).
