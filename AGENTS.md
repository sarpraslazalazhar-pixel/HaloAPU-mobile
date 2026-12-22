# AGENTS.md — Panduan Proyek & Dokumentasi Halo APU Mobile

Berkas ini adalah acuan resmi bagi **AI Coding Agent** (Antigravity, Claude Code, Codex, Gemini CLI, dan agent lain) maupun developer yang bekerja di repositori **Halo APU Mobile** (`halo_apu_mobile`).

---

## 1. Gambaran Cepat Aplikasi

- **Stack Inti**: Flutter (`3.47.7` pada CI, Dart SDK `>=3.8.0 <4.0.0`), `flutter_riverpod ^2.4.9`, `go_router ^12.1.1`, `dio ^5.11.0`, `freezed_annotation ^3.1.0` + `json_annotation ^4.12.0`, `hive ^2.2.3` + `hive_flutter ^1.1.0`, `flutter_secure_storage ^10.3.1`, `firebase_core ^4.12.1` + `firebase_messaging ^16.4.3`, `flutter_local_notifications ^22.2.0`, `local_auth ^3.0.2`, `file_picker ^11.0.3`, `image_picker ^1.2.3`, `open_filex ^4.7.0`, `cached_network_image ^3.4.1`, `connectivity_plus 6.1.1`.
- **Versi & Flavor (`pubspec.yaml`, `lib/core/config/app_flavor.dart`, `android/app/build.gradle.kts`)**:
  - Versi aplikasi saat ini: `1.1.0+5`.
  - `staging` *(default `FLAVOR`)*: applicationId `id.haloapu.mobile.staging`, API `https://dev.haloapu.id/api`, Web `https://dev.haloapu.id`, menampilkan banner `STAGING` pada pojok kanan atas.
  - `production`: applicationId `id.haloapu.mobile`, API `https://haloapu.apudev.id/api`, Web `https://haloapu.apudev.id`.
- **Peran & Keamanan**:
  - Melayani **User (Pengaju)** dan **Admin / Operator / Koordinator / Super Admin** melalui API Laravel Sanctum (`/api/*`) dengan *Lock Device* (`device_id` via `DeviceService`), *Biometric Lock* (`BiometricService` + `AppLockGate`), serta penanganan `401` single-flight (`SessionManager`).
  - Seluruh lampiran internal diambil melalui endpoint terautentikasi `/api/attachments/serve?path=...` dengan validasi origin HTTPS (`ApiConfig.isTrustedOrigin`), bukan URL `/storage/` publik.
- **Konvensi & Gotcha Teknis Penting**:
  - **Offline-first SWR**: Cache API tersimpan di Hive box `api_cache` (`CacheService`), draf formulir tiket di `ticket_drafts`, antrean pembuatan tiket offline di `pending_tickets` (`PendingTicketService`), dan fallback dashboard di `SafeSecureStorage`.
  - **Navigasi `go_router` (`lib/core/router/app_router.dart`)**: Route detail tiket (`/tickets/detail`, `/tickets/user/detail`, `/tickets/admin/detail`) menerima `TicketModel` melalui `state.extra`.
  - **Penanganan `XFile` pada `dart:io` (`cross_file`)**: Di Android/IO, `XFile.fromData(bytes, name: ...)` mengabaikan parameter `name:` jika `path` kosong. Gunakan `AttachmentService.pickDocumentFiles()` (memakai `FileType.any` agar seluruh dokumen non-gambar tidak terblokir oleh filter `EXTRA_MIME_TYPES` Android) yang memprioritaskan `pf.path` asli dan selalu menyertakan `path:` saat fallback ke `XFile.fromData`.
  - **Freezed & JSON Codegen**: Setiap perubahan model `@freezed` wajib menjalankan `dart run build_runner build --delete-conflicting-outputs` dan menyertakan file `.freezed.dart` / `.g.dart`.
  - **Design Tokens**: Warna, tipografi (`google_fonts`), dan radius terpusat di `lib/core/theme/app_theme.dart` — hindari hardcode warna tema atau radius berulang di screen.
  - **Bahasa**: Seluruh teks UI, pesan error, dan dokumentasi menggunakan Bahasa Indonesia.

### Perintah Pengembangan & Verifikasi Standar
- Analisis statis & lint Dart: `flutter analyze`
- Menjalankan seluruh suite test Flutter: `flutter test`
- Regenerasi kode Freezed & JSON Serializable: `dart run build_runner build --delete-conflicting-outputs`
- Menjalankan lokal per flavor: `run_staging.bat` (atau `./run_staging.sh`) dan `run_production.bat` (atau `./run_production.sh`)
- Build APK rilis produksi: `flutter build apk --flavor production --dart-define=FLAVOR=production --release`

---

## 2. Peta Dokumentasi Pusat (`docs/`)

Seluruh dokumentasi aktif tersimpan di folder `docs/`:

- **Indeks & SOP Dokumentasi**: [`docs/README.md`](docs/README.md)
- **Arsitektur Sistem & Stack**: [`docs/architecture.md`](docs/architecture.md)
- **Changelog Lintas Modul**: [`docs/CHANGELOG.md`](docs/CHANGELOG.md)
- **Panduan Build, Flavor, Signing & CI/CD**: [`docs/build-and-release.md`](docs/build-and-release.md)
- **Catatan Rilis Fitur Ibadah**: [`docs/releases/RELEASE-NOTES-IBADAH.md`](docs/releases/RELEASE-NOTES-IBADAH.md) *(jangan ubah kecuali diminta)*
- **Dokumen Referensi / PRD Awal**: [`PRDFlutter.md`](PRDFlutter.md) & [`Halo APU.md`](Halo%20APU.md) *(referensi historis awal, jangan dijadikan acuan override kode aktual)*

### Peta 8 Modul Dokumentasi (`docs/modules/`)

| Kode | Modul | Berkas Dokumentasi |
| :--- | :--- | :--- |
| `MOB-01` | Autentikasi, Sesi, Biometrik & Manajemen Profil | [`docs/modules/01-autentikasi-sesi-dan-profil.md`](docs/modules/01-autentikasi-sesi-dan-profil.md) |
| `MOB-02` | Tiketing, Lampiran Dokumen, Diskusi & Antrean Offline | [`docs/modules/02-tiketing-lampiran-dan-offline.md`](docs/modules/02-tiketing-lampiran-dan-offline.md) |
| `MOB-03` | Live Monitor, Booking Ruangan/Kendaraan & Peminjaman Alat | [`docs/modules/03-monitor-booking-dan-peminjaman-alat.md`](docs/modules/03-monitor-booking-dan-peminjaman-alat.md) |
| `MOB-04` | Dasbor Operasional User/Admin & Rating CSAT | [`docs/modules/04-dasbor-dan-csat.md`](docs/modules/04-dasbor-dan-csat.md) |
| `MOB-05` | Notifikasi In-App, FCM & Background Worker Android | [`docs/modules/05-notifikasi-fcm-dan-worker.md`](docs/modules/05-notifikasi-fcm-dan-worker.md) |
| `MOB-06` | Fitur Ibadah (Jadwal Shalat, Dzikir & Al-Qur'an Digital) | [`docs/modules/06-fitur-ibadah.md`](docs/modules/06-fitur-ibadah.md) |
| `MOB-07` | Ketahanan Jaringan, Cache Offline, Navigasi & UI Inti | [`docs/modules/07-offline-cache-dan-ui-inti.md`](docs/modules/07-offline-cache-dan-ui-inti.md) |
| `MOB-08` | Flavor Aplikasi, In-App Update SHA-256 & Pipeline Rilis | [`docs/modules/08-flavor-update-dan-rilis.md`](docs/modules/08-flavor-update-dan-rilis.md) |
| `MOB-09` | Jadwal & Monitoring Kebersihan OB | [`docs/modules/09-jadwal-dan-monitoring-kebersihan-ob.md`](docs/modules/09-jadwal-dan-monitoring-kebersihan-ob.md) |

---

## 3. Aturan Wajib Living Documentation (SOP Pembaruan Setiap Perbaikan)

Agent **WAJIB** menjaga agar dokumen modul tetap akurat setelah menyentuh codebase:

1. **Baca sebelum mengubah**: Sebelum memperbaiki bug atau menambah fitur pada modul mana pun, baca file `docs/modules/XX-*.md` yang relevan untuk memahami kontrak API, perilaku cache offline, alur navigasi, dan validasi di sisi mobile.
2. **Perbarui spesifikasi bila kontrak berubah**: Jika perbaikan atau fitur baru mengubah perilaku UI/API, route `go_router`, model Freezed, penyimpanan lokal (Hive/`SharedPreferences`/`SafeSecureStorage`), atau test, perbarui seksi `2` s.d. `5` pada file modul `docs/modules/XX-*.md` terkait (serta [`docs/architecture.md`](docs/architecture.md) / [`docs/build-and-release.md`](docs/build-and-release.md) jika berdampak arsitektural atau build/CI).
3. **Wajib tambah baris baru di Bagian 6**: Setiap kali menyelesaikan perbaikan bug (`Fix`), fitur baru (`Feat`), refactor (`Refactor`), optimasi (`Perf`), atau perbaikan keamanan (`Security`), **tambahkan 1 baris baru di PALING ATAS tabel `## 6. Riwayat Perubahan & Perbaikan`** pada file modul yang disentuh:
   ```markdown
   | YYYY-MM-DD | `Fix`/`Feat`/`Refactor`/`Perf`/`Security`/`Docs` | Ringkasan perubahan & dampaknya | `<commit / file>` |
   ```
   *(Jangan menghapus riwayat lama; selalu sisipkan entri terbaru di baris teratas setelah header tabel).*
4. **Perbarui Changelog untuk Rilis / Lintas Modul**: Bila pekerjaan melibatkan banyak modul atau merupakan milestone rilis fitur baru, tambahkan juga ringkasan di baris teratas [`docs/CHANGELOG.md`](docs/CHANGELOG.md).
5. **Integritas Aset Historis & Catatan Rilis**: Jangan mengedit atau memindahkan berkas di [`docs/releases/`](docs/releases/RELEASE-NOTES-IBADAH.md) (beserta aset `.png` di dalamnya) maupun [`PRDFlutter.md`](PRDFlutter.md) dan [`Halo APU.md`](Halo%20APU.md) kecuali diminta langsung oleh pengguna.
