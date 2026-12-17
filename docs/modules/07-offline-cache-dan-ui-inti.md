# Modul 07 — Ketahanan Offline, Cache, Tema & Komponen UI Inti

> **Kode Modul:** `MOB-07`  
> **Cakupan Peran:** Lintas Peran (Seluruh Aplikasi)  
> **Terakhir Diperbarui:** 2026-12-16  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini mendefinisikan fondasi lintas-modul aplikasi mobile HaloAPU: klien HTTP terpusat dengan kebijakan timeout/retry, pemantauan konektivitas dan kualitas jaringan, layanan cache Hive terstruktur, routing aplikasi, sistem tema desain, utilitas tanggal/waktu lokal, serta pustaka widget bersama (*shared UI components*).

---

## 2. Daftar Fitur & Perilaku

### 2.1 Klien HTTP & Ketahanan Jaringan (`ApiClient`, `NetworkResilience`)
- **`ApiClient`** (`lib/data/api/api_client.dart`):
  - Mengonfigurasi instance `Dio` global dengan batas waktu standar: `connectTimeout` **10 detik**, `receiveTimeout` **18 detik**, dan `sendTimeout` **20 detik**.
  - Menyediakan konstanta khusus unggahan berkas besar (`uploadSendTimeout` **60 detik**, `uploadReceiveTimeout` **45 detik**).
  - Menyertakan interceptor autentikasi untuk membaca token dari `SafeSecureStorage`, retry otomatis permintaan `GET` hingga `maxGetRetries = 2` kali, deteksi koneksi lambat (`slowThresholdMs = 4000` ms), dan propagasi respons `401` ke `SessionManager`.
- **`NetworkResilience`** (`lib/data/api/network_resilience.dart`):
  - Mengklasifikasikan kegagalan jaringan (`isNetworkFailure`) agar layar error dan formulir menampilkan pesan koneksi yang jelas alih-alih rincian exception mentah.

### 2.2 Pemantauan Konektivitas, Auto-Sync & Banner Status (`OfflineBanner`)
- **`ConnectivityNotifier`, `NetworkQualityNotifier`, `PendingTicketCountNotifier` & `PendingTicketsNotifier`** (`lib/core/providers/connectivity_provider.dart`):
  - Mengekspos `connectivityProvider` (`bool`), `networkQualityProvider` (`NetworkQuality`), `pendingTicketCountProvider` (`int`), dan `pendingTicketsProvider` (`List<PendingTicketItem>`).
  - Menjalankan sinkronisasi antrean otomatis saat konektivitas berubah menjadi online, saat aplikasi kembali ke foreground (`AppLifecycleState.resumed` -> `checkNow()`), serta lewat *periodic retry timer* ringan setiap **45 detik** yang hanya aktif selama online dan masih terdapat antrean berstatus `queued`.
- **`OfflineBanner`** (`lib/presentation/widgets/offline_banner.dart`):
  - Banner tipis non-intrusif di bagian atas konten layar yang menyesuaikan tampilan untuk kondisi offline, sinyal lemah (`NetworkQuality.slow`), antrean menunggu sync, serta peringatan merah bila terdapat item antrean berstatus `failed` (*Perlu ditinjau*). Dilengkapi tombol **Lihat** (`PendingTicketQueueSheet.show`), **Kirim**, atau **Muat Ulang**.

### 2.3 Layanan Cache Lokal (`CacheService`)
- **`CacheService`** (`lib/core/services/cache_service.dart`):
  - Menginisialisasi dan mengelola Hive box terpusat (`CacheService.boxName`).
  - Menyimpan data JSON/primitif dengan dukungan *time-to-live* (`put(..., ttlSeconds: ...)`), pembacaan cache aktif (`get`), fallback data kedaluwarsa saat offline (`getStale`), serta pembersihan selektif (`remove`, `removeByPrefix`).

### 2.4 Tema, Navigasi, Error Boundary & Widget Bersama
- **Tema (`AppTheme`)**: Material 3 `lightTheme` dengan tipografi `Plus Jakarta Sans` (`GoogleFonts.plusJakartaSansTextTheme`), latar `#F7FAFC` (`lightBg`), warna merek `oceanWater` (`#00B8D9`) & `brilliantBlue` (`#0066FF`), warna semantik (`success`, `warning`, `danger`, `darkBg`, `slateGrey`), dan `primaryGradient`.
- **Router (`appRouter`, `rootNavigatorKey`)**: Mengelola 24 rute via `GoRouter` dengan transisi `_fadeSlidePage` serta halaman fallback kesalahan `AppErrorView` di `errorBuilder`.
- **Global Error Widget (`AppErrorView`)**: Dipasang pada `ErrorWidget.builder` di `main.dart` (`fullPage: false` dengan perlindungan `LayoutBuilder` untuk slot sempit `<72px` tinggi atau `<140px` lebar) serta pada `GoRouter.errorBuilder` (`fullPage: true`).
- **Navigasi Bawah (`UserBottomNav`, `AdminBottomNav`)**: Menyediakan navigasi utama bertakik (*notched* untuk FAB `+`) serta helper `bottomNavScrollClearance(context)` (`108.0 + bottomInset + extra`) agar daftar gulir tidak tertutup bilah bawah.
- **Utilitas & Widget Tambahan**:
  - `date_formatter.dart`: `parseToLocal` (menormalisasi string tanggal server tanpa zona waktu menjadi UTC -> waktu lokal), `formatDateTime` (`dd MMM yyyy, HH:mm`), dan `getTimeGreeting` (`Selamat pagi`/`siang`/`sore`/`malam`).
  - `AnimatedSuccessCheck`, `AppAvatar`, `AuthAttachmentImage`, `EntranceAnimation`, `ImageDoodleScreen`, `PaginationFooter`, `Shimmer`.

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Perlindungan Layar Terhadap Overflow**: `AppErrorView._buildInline` mengecek `constraints.maxHeight` dan `maxWidth` agar bila widget di dalam `Row` atau kartu sempit gagal dirender, widget pengganti tidak memicu error sekunder.
- **Normalisasi Waktu Server (`parseToLocal`)**: Timestamp tanpa sufiks `Z` atau offset eksplisit diperlakukan sebagai UTC sebelum dikonversi ke `.toLocal()`, sehingga jam balasan chat dan detail tiket konsisten di zona waktu perangkat (WIB/WITA/WIT).
- **Kebijakan Retry Aman**: Auto-retry hanya dijalankan untuk metode idempoten (`GET`) agar permintaan tulis (`POST`/`PUT`) tidak menimbulkan duplikasi di server.

---

## 4. Arsitektur Teknis & Pemetaan Kode

- **Jaringan & State Konektivitas**:
  - `lib/data/api/api_client.dart`
  - `lib/data/api/network_resilience.dart`
  - `lib/core/providers/connectivity_provider.dart`
- **Cache, Routing, Tema & Utilitas**:
  - `lib/core/services/cache_service.dart`
  - `lib/core/router/app_router.dart`
  - `lib/core/theme/app_theme.dart`
  - `lib/core/utils/date_formatter.dart`
- **Root App**: `lib/main.dart` (`HaloApuApp`, inisialisasi Hive, `ErrorWidget.builder`)
- **Shared Widgets (`lib/presentation/widgets/`)**:
  - `animated_success_check.dart`
  - `app_avatar.dart`
  - `app_error_view.dart`
  - `auth_attachment_image.dart`
  - `custom_bottom_nav.dart`
  - `entrance_animation.dart`
  - `image_doodle_screen.dart`
  - `offline_banner.dart`
  - `pagination_footer.dart`
  - `shimmer.dart`

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Penyimpanan Lokal**: Hive box `ticket_drafts` (`main.dart`), box antrean offline (`PendingTicketService`), dan box cache terpusat (`CacheService`).
- **Test Terkait**:
  - `test/core/services/offline_resilience_test.dart`
  - `test/core/services/pending_ticket_service_test.dart`
  - `test/core/utils/date_formatter_test.dart`
  - `test/presentation/widgets/animated_success_check_test.dart`
  - `test/presentation/widgets/app_error_view_test.dart`
  - `test/presentation/tickets/widgets/pending_ticket_queue_section_test.dart`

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
| 2026-12-16 | `Feat` | Tambah `pendingTicketsProvider`, periodic foreground retry `45s` saat ada antrean `queued`, pemicu `AppLifecycleState.resumed` di `main.dart`, serta tombol **Lihat** & indikator gagal validasi pada `OfflineBanner`. | `connectivity_provider.dart`, `main.dart`, `offline_banner.dart` |
| 2026-12-16 | `Docs` | Dokumentasi awal modul Ketahanan Offline, Cache, Tema & Komponen UI Inti mobile berdasarkan codebase aktual. | `docs/modules/07-offline-cache-dan-ui-inti.md` |
| 2026-12-16 | `Fix` | Tambah konstanta `ApiClient.uploadSendTimeout` (60s) dan `uploadReceiveTimeout` (45s) untuk mencegah timeout saat unggah berkas dokumen di `TicketService`. | `lib/data/api/api_client.dart` |
