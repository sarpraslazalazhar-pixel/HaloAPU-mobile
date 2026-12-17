# Modul 04 — Dasbor Operasional & Penilaian CSAT

> **Kode Modul:** `MOB-04`  
> **Cakupan Peran:** User (Pengaju), Admin / Operator / Koordinator / Super Admin  
> **Terakhir Diperbarui:** 2026-12-16  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini mengelola layar beranda (dasbor) khusus User dan Admin/Petugas beserta sistem survei kepuasan layanan (*Customer Satisfaction* / CSAT) dan riwayat rating tiket.

---

## 2. Daftar Fitur & Perilaku

### 2.1 Dasbor User (`/dashboard/user`)
- **`UserDashboardScreen`**:
  - Melakukan hidrasi data cache lokal terlebih dahulu (`_hydrateCacheAndFetch()`) sebelum mengambil data dasbor terbaru via `DashboardRepository` (`dashboardRepositoryProvider`).
  - Menampilkan avatar & ringkasan profil (`userProfileProvider`, `AppAvatar`), salam waktu dinamis (`TimeGreetingText`), banner status koneksi (`OfflineBanner`), tombol akses cepat buat tiket & monitor, daftar tiket terbaru bergulir horizontal (`HorizontalRecentTickets` tersambung ke `userTicketProvider`), pengingat rating tertunda (`PendingRatingSection`), serta kartu akses fitur Ibadah (`IbadahHubCard`).
  - Memulai layanan sinkronisasi latar saat inisialisasi: `PushNotificationService.startRealtimePoller()`, `PushNotificationService.syncFcmTokenWithBackend()`, `AppPermissionDialog.showIfRequired(context)`, dan `AppUpdateDialog.checkAndShow(context)`.

### 2.2 Dasbor Admin (`/dashboard/admin`)
- **`AdminDashboardScreen`**:
  - Menghidrasi cache awal lalu memuat ringkasan operasional/antrean tiket petugas melalui `DashboardRepository`.
  - Merender pengingat CSAT tertunda (`PendingRatingSection` + `csatProvider.notifier.fetchPendingCsat()`), `IbadahHubCard`, banner offline (`OfflineBanner`), dan sinkronisasi notifikasi/izin/pembaruan aplikasi.

### 2.3 Pengiriman Rating CSAT & Riwayat Rating (`/ratings/history`, `/ratings/admin`)
- **Pengelolaan Antrean & Cache CSAT (`CsatNotifier`, `CsatRepository`)**:
  - `CsatNotifier` langsung mengisi state awal dari cache jika tersedia (`CsatRepository.readCachedPendingIfPresent()`), lalu memuat `fetchPendingCsat()` dan `fetchCsatHistory()`.
  - Setelah rating dikirim, `CsatNotifier.markTicketRated(ticketId)` menghapus tiket terkait secara langsung dari daftar tertunda menggunakan normalisasi ID (`CsatRepository.normalizeTicketId`).
- **Pengiriman Rating (`RatingRepository.submitRating`)**:
  - Mengirim skor (`rating`) dan komentar (`komentar`) ke `POST /api/tickets/{ticketId}/rate` (menangani status `200`/`201`, serta `422` bila tiket belum memenuhi syarat atau sudah dinilai).
- **Layar Riwayat Rating (`RatingHistoryScreen`, `RatingNotifier`)**:
  - Melayani rute `/ratings/history` (untuk user, memakai `ratingProvider`) dan `/ratings/admin` (untuk admin dengan `isAdmin: true`, memakai `adminRatingProvider`).
  - Mendukung *infinite scroll* pagination (`_onScroll` memicu `notifier.loadMore()`) dan *pull-to-refresh*.
  - `RatingRepository.getRatingHistory` memanggil `GET /api/ratings?page=...&per_page=...` serta menormalisasi nilai `score` (`String`/`num`/`null`) menjadi `int` sebelum deserialisasi `RatingModel`.
  - Menggunakan widget interaktif `AnimatedStarRating` untuk input dan tampilan bintang kepuasan.

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Zero-Blocking Cache Hydration**: Dasbor dan `CsatNotifier` menampilkan snapshot terakhir dari `CacheService` bila sudah ada, dan tidak menimpa data yang sudah tampil dengan error jaringan saat pengguna sedang offline (kecuali bila belum ada nilai maupun saat token invalid `401`).
- **Sinkronisasi Penilaian Antar-Layar**: Penilaian yang dikirim dari `PendingRatingSection` maupun halaman detail tiket memanggil `markTicketRated` sehingga kartu pengingat langsung hilang tanpa menunggu polling ulang.

---

## 4. Arsitektur Teknis & Pemetaan Kode

### Rute Navigasi
| Rute | Layar | Peran |
| :--- | :--- | :--- |
| `/dashboard/user` | `UserDashboardScreen` | User (Pengaju) |
| `/dashboard/admin` | `AdminDashboardScreen` | Admin / Operator / Superadmin |
| `/ratings/history` | `RatingHistoryScreen(isAdmin: false)` | User (Pengaju) |
| `/ratings/admin` | `RatingHistoryScreen(isAdmin: true)` | Admin / Operator / Superadmin |

### Repositories, Providers, Models & Widgets
- **Repositories**:
  - `lib/data/repositories/dashboard_repository.dart` (`dashboardRepositoryProvider`, `DashboardRepository`)
  - `lib/data/repositories/csat_repository.dart` (`CsatRepository`)
  - `lib/data/repositories/rating_repository.dart` (`ratingRepositoryProvider`, `RatingRepository`)
- **Providers**:
  - `lib/presentation/dashboard/providers/csat_provider.dart` (`CsatNotifier`, `CsatState`, `csatProvider`)
  - `lib/presentation/ratings/providers/rating_provider.dart` (`RatingNotifier`, `ratingProvider`, `adminRatingProvider`)
- **Models**:
  - `lib/domain/models/csat_model.dart` (`CsatModel`, `PendingCsatModel`)
  - `lib/domain/models/rating_model.dart` (`RatingModel` + `.freezed.dart`, `.g.dart`)
- **Screens & Widgets**:
  - `lib/presentation/dashboard/user_dashboard_screen.dart` (`UserDashboardScreen`)
  - `lib/presentation/dashboard/admin_dashboard_screen.dart` (`AdminDashboardScreen`)
  - `lib/presentation/dashboard/widgets/{horizontal_recent_tickets,ibadah_hub_card,pending_rating_section,time_greeting_text}.dart`
  - `lib/presentation/ratings/rating_history_screen.dart` (`RatingHistoryScreen`)
  - `lib/presentation/widgets/animated_star_rating.dart`

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Cache Lokal (`CacheService` / Hive)**: Snapshot dasbor User/Admin dan daftar `PendingCsatModel` tersimpan di box cache lokal agar tampilan beranda tetap instan saat *cold start* maupun offline.
- **Test Terkait**:
  - `test/presentation/dashboard/widgets/pending_rating_section_test.dart`
  - `test/presentation/dashboard/widgets/time_greeting_text_test.dart`
  - `test/presentation/ratings/rating_history_screen_test.dart`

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
| 2026-12-16 | `Docs` | Dokumentasi awal modul Dasbor Operasional & Penilaian CSAT mobile berdasarkan codebase aktual. | `docs/modules/04-dasbor-dan-csat.md` |
