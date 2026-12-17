# Modul 05 — Notifikasi In-App, FCM Push & Android Background Worker

> **Kode Modul:** `MOB-05`  
> **Cakupan Peran:** User (Pengaju), Admin / Operator / Koordinator / Super Admin  
> **Terakhir Diperbarui:** 2026-12-16  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini mengatur pengiriman, pengambilan, dan tampilan notifikasi pada aplikasi mobile melalui tiga lapis pengantaran yang saling melengkapi: Firebase Cloud Messaging (FCM), *realtime foreground poller*, serta Android native *background worker* (`HaloApuNotificationWorker`) dengan penyimpanan kredensial terenkripsi perangkat keras.

---

## 2. Daftar Fitur & Perilaku

### 2.1 Daftar Notifikasi In-App (`NotificationScreen` & `NotificationNotifier`)
- Rute `/notifications` (User) dan `/notifications/admin` (Admin, `isAdmin: true`).
- **Pemuatan & Cache**: `NotificationNotifier` memuat halaman pertama dari cache (`NotificationRepository.getCachedPage1()`) untuk tampilan langsung, lalu menyinkronkan ke API dan mendukung *infinite scroll* pagination (`loadMore()`).
- **Klasifikasi Tipe (`NotificationType`)**:
  - Mendukung 9 tipe terstruktur: `ticket`, `reply`, `solved`, `revision`, `rejected`, `csat`, `sla`, `edited`, dan `appUpdate` (`@JsonValue('app_update')`).
  - Deserialisasi defensif `NotificationModel.safeFromJson` membaca field `type` dan `createdAt`/`created_at` dari root payload maupun objek bersarang `data` dan `meta`.
  - Notifikasi bertipe `appUpdate` menyertakan metadata `versionName` dan `buildNumber` yang dapat memicu pengecekan/dialog pembaruan aplikasi (`AppUpdateDialog`).
- **Tandai Terbaca & Lencana Belum Dibaca**: `unreadCount` menghitung item dengan `isRead == false`; `markAsRead(id)` memperbarui state UI lebih dulu dan mencatat status seen.

### 2.2 Push Notification FCM, Realtime Poller & Diagnostik Izin
- **`PushNotificationService`**:
  - Mendaftarkan dan menyinkronkan token perangkat ke backend (`syncFcmTokenWithBackend()`).
  - Menjalankan `startRealtimePoller()` ketika pengguna berada di aplikasi (dasbor aktif) agar notifikasi tetap diterima tepat waktu walaupun server shared hosting tidak mengaktifkan WebSocket atau layanan FCM terhambat.
  - Menyediakan `getDiagnosticStatus()` untuk memeriksa kesiapan izin, ketersediaan FCM (`fcmReady`, `isPlaceholderConfig`), status background worker (`backgroundWorkerActive`), dan status poller aktif (`realtimePollerActive`).
- **`PermissionService` & `AppPermissionDialog`**:
  - Memeriksa apakah prompt izin awal perlu ditampilkan (`PermissionService.shouldShowPermissionPrompt()`) serta meminta izin notifikasi (`requestNotificationPermission()`, `isNotificationPermissionGranted()`).
- **`NotificationStatusSheet`**:
  - Bottom sheet diagnostik yang menampilkan status kelengkapan tiap kanal notifikasi beserta tombol pemicu izin sistem dan sinkronisasi ulang FCM.

### 2.3 Android Background Worker (`MainActivity`, `HaloApuNotificationWorker`, `SecureWorkerStore`)
- Pada Android, `MainActivity` (`FlutterFragmentActivity`) menyediakan `MethodChannel` `"id.haloapu.mobile/background_worker"` dengan handler:
  - `configureWorker`: Menerima `authToken`, `baseUrl`, `releaseChannel`, `seenIds`, dan `baselineSet`; menyimpannya lewat `SecureWorkerStore.saveConfig(...)` dan menjadwalkan `HaloApuNotificationWorker.schedulePeriodicWork` serta `scheduleQuickCheck`.
  - `scheduleQuickCheck`: Menjalankan pengecekan cepat bila `SecureWorkerStore.getAuthToken` tidak kosong.
  - `markNotificationSeen` / `getSeenNotificationIds`: Menjaga sinkronisasi ID notifikasi yang sudah dilihat antara Flutter dan worker native.
  - `clearWorker`: Memanggil `SecureWorkerStore.clearAuth` dan `HaloApuNotificationWorker.cancelAllWork` saat logout/sesi berakhir.
  - `consumeLaunchPayload`: Mengambil payload notifikasi saat aplikasi diluncurkan lewat tap notifikasi lokal worker.

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Keamanan Token di Background Worker (`SecureWorkerStore`)**:
  - Token Bearer **tidak pernah** disimpan sebagai plaintext; `SecureWorkerStore` mengenkripsi token menggunakan **AES-256-GCM** (`AES/GCM/NoPadding`, GCM tag `128` bit) dengan kunci simetris `haloapu_bg_worker_key_v1` yang disimpan di **`AndroidKeyStore`**.
  - Konfigurasi non-rahasia (`base_url`, `release_channel`, `baseline_set`, `notified_ids`) disimpan di `SharedPreferences` privat (`haloapu_bg_worker_prefs`).
  - Daftar `notified_ids` dibatasi hingga **50** entri terbaru (`MAX_NOTIFIED_IDS = 50`) untuk mencegah duplikasi notifikasi lokal maupun pertumbuhan data berlebih.
- **Pembersihan Saat Logout / `401`**: Ketika sesi berakhir melalui `SessionManager`, `clearWorker` wajib dipanggil agar background worker berhenti dan token terhapus.

---

## 4. Arsitektur Teknis & Pemetaan Kode

### Rute Navigasi
| Rute | Layar | Keterangan |
| :--- | :--- | :--- |
| `/notifications` | `NotificationScreen(isAdmin: false)` | Pusat notifikasi User |
| `/notifications/admin` | `NotificationScreen(isAdmin: true)` | Pusat notifikasi Admin/Petugas |

### Services, Repositories, Providers, Models & Native Kotlin
- **Services**: `lib/core/services/push_notification_service.dart`, `lib/core/services/permission_service.dart`.
- **Repository**: `lib/data/repositories/notification_repository.dart`.
- **Provider & Model**: `lib/presentation/notifications/providers/notification_provider.dart` (`NotificationNotifier`, `notificationProvider`), `lib/domain/models/notification_model.dart` (`NotificationModel`, `NotificationType` + `.freezed.dart`, `.g.dart`).
- **Screens & Widgets**: `lib/presentation/notifications/notification_screen.dart`, `lib/presentation/widgets/app_permission_dialog.dart`, `lib/presentation/widgets/notification_status_sheet.dart`.
- **Android Native**:
  - `android/app/src/main/kotlin/id/haloapu/mobile/MainActivity.kt`
  - `android/app/src/main/kotlin/id/haloapu/mobile/HaloApuNotificationWorker.kt`
  - `android/app/src/main/kotlin/id/haloapu/mobile/SecureWorkerStore.kt`
  - `android/app/src/main/AndroidManifest.xml`

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Penyimpanan Native**: `SharedPreferences` (`haloapu_bg_worker_prefs`) + kunci kriptografi di `AndroidKeyStore` (`haloapu_bg_worker_key_v1`).
- **MethodChannel**: `"id.haloapu.mobile/background_worker"`.
- **Test Terkait**:
  - `test/core/services/background_notification_test.dart`
  - `test/presentation/notifications/notification_navigation_test.dart`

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
| 2026-12-16 | `Docs` | Dokumentasi awal modul Notifikasi In-App, FCM Push & Android Background Worker berdasarkan codebase aktual. | `docs/modules/05-notifikasi-fcm-dan-worker.md` |
