# Dokumentasi Aplikasi Halo APU Mobile

Selamat datang di pusat dokumentasi **Halo APU Mobile** (aplikasi mobile Helpdesk & Operasional internal Al Azhar Peduli berbasis Flutter). Seluruh dokumentasi di direktori `docs/` disusun agar sinkron 100% dengan kode sumber aktual aplikasi (*Living Documentation*).

---

## Peta Dokumen Utama

| Dokumen | Kegunaan |
| :--- | :--- |
| [Arsitektur Sistem](architecture.md) | Gambaran stack teknologi Flutter/Android, arsitektur 4 layer (`core`, `data`, `domain`, `presentation`), keamanan sesi/biometrik/lampiran privat, strategi offline-first SWR, serta diagram relasi 8 modul. |
| [Changelog Lintas Modul](CHANGELOG.md) | Catatan kronologis rilis dan perubahan signifikan aplikasi mobile di tingkat produk. |
| [Panduan Build & Rilis](build-and-release.md) | Konfigurasi flavor `staging`/`production`, skrip lokal, release keystore Android, Firebase config, dan workflow GitHub Actions `.github/workflows/build.yml`. |
| [Catatan Rilis Fitur Ibadah](releases/RELEASE-NOTES-IBADAH.md) | Dokumentasi rilis fitur Jadwal Shalat, Dzikir Pagi & Petang, dan Al-Qur'an Digital beserta tangkapan layar Web & Mobile. |
| [Panduan Agent Root (`AGENTS.md`)](../AGENTS.md) | Instruksi wajib untuk coding agent (Antigravity, Codex, Gemini CLI, dll.) agar membaca dan memperbarui dokumentasi modul setiap ada perubahan kode. |
| [Panduan Claude Code (`CLAUDE.md`)](../CLAUDE.md) | Instruksi pendamping untuk Claude Code yang terhubung dengan `AGENTS.md` dan `docs/modules/`. |
| [PRD Awal Mobile (`PRDFlutter.md`)](../PRDFlutter.md) | Dokumen spesifikasi desain & cakupan awal aplikasi Flutter *(referensi historis)*. |
| [Referensi Fitur Web (`Halo APU.md`)](../Halo%20APU.md) | Catatan referensi sistem web Laravel HaloAPU *(referensi historis)*. |

---

## Daftar Modul Halo APU Mobile

| Kode | Modul | Cakupan Utama | Berkas |
| :--- | :--- | :--- | :--- |
| `MOB-01` | Autentikasi, Sesi, Biometrik & Manajemen Profil | Login terpadu User/Admin (`/api/login`), Lock Device, Reset Device Admin, Lupa Sandi, Profil & Crop Avatar, Ganti Sandi, Deaktivasi Akun, Biometric `AppLockGate`, `SessionManager` 401 | [01-autentikasi-sesi-dan-profil.md](modules/01-autentikasi-sesi-dan-profil.md) |
| `MOB-02` | Tiketing, Lampiran Dokumen, Diskusi & Antrean Offline | Wizard 4 langkah, form dinamis bersyarat, draf Hive & antrean offline, daftar & detail tiket User/Admin, status/antrean kerja/jam kerja, edit form, diskusi/edit komentar, revisi, coret gambar, pemilih & viewer dokumen PDF/Word/Excel/PPT/CSV/ZIP | [02-tiketing-lampiran-dan-offline.md](modules/02-tiketing-lampiran-dan-offline.md) |
| `MOB-03` | Live Monitor, Booking Ruangan/Kendaraan & Peminjaman Alat | Pantauan aset & kalender `/monitor`, validasi jadwal anti-bentrok, selesai ruangan lebih awal, konfirmasi booking info-only, serah-terima, lapor kembali & pengembalian alat dengan lampiran | [03-monitor-booking-dan-peminjaman-alat.md](modules/03-monitor-booking-dan-peminjaman-alat.md) |
| `MOB-04` | Dasbor Operasional User/Admin & Rating CSAT | Dasbor User & Admin, sapaan waktu otomatis, bagian *Ditugaskan ke Saya*, kartu ringkasan cepat Ibadah, rating CSAT tertunda, riwayat rating User/Admin | [04-dasbor-dan-csat.md](modules/04-dasbor-dan-csat.md) |
| `MOB-05` | Notifikasi In-App, FCM & Background Worker Android | Push FCM foreground/background, channel `high_importance_channel`, WorkManager fallback native Android (`HaloApuNotificationWorker` + `SecureWorkerStore`), deduplikasi 3 arah, pusat notifikasi & status izin | [05-notifikasi-fcm-dan-worker.md](modules/05-notifikasi-fcm-dan-worker.md) |
| `MOB-06` | Fitur Ibadah (Jadwal Shalat, Dzikir & Al-Qur'an Digital) | Jadwal Shalat `myquran.com` + 25 kota fallback, Dzikir Pagi & Petang Ust. Yazid Jawas 100% offline dengan tasbih interaktif, Al-Qur'an Digital `equran.id` dengan bookmark & LRU cache 15 surah | [06-fitur-ibadah.md](modules/06-fitur-ibadah.md) |
| `MOB-07` | Ketahanan Jaringan, Cache Offline, Navigasi & UI Inti | `ApiClient` Dio, `NetworkResilience` (fast-fail offline, retry GET, deteksi sinyal lambat), `CacheService` Hive SWR, `connectivityProvider`, `go_router` guards, tema & widget global | [07-offline-cache-dan-ui-inti.md](modules/07-offline-cache-dan-ui-inti.md) |
| `MOB-08` | Flavor Aplikasi, In-App Update SHA-256 & Pipeline Rilis | `FlavorConfig` staging/production, pengecekan `/api/app-version`, verifikasi checksum SHA-256 & instalasi APK in-place via `OpenFilex`, trigger FCM `app_update`, CI/CD GitHub Actions | [08-flavor-update-dan-rilis.md](modules/08-flavor-update-dan-rilis.md) |
| `MOB-09` | Jadwal & Monitoring Kebersihan OB | Dashboard OB, QR Scanner `mobile_scanner`, checklist kamera-only WebP `<=1280px`, antrean offline `PendingCleaningService`, bottom sheet read-only Admin, Monitoring OB `ob_report`/`superadmin`, pintasan Lapor Kerusakan | [09-jadwal-dan-monitoring-kebersihan-ob.md](modules/09-jadwal-dan-monitoring-kebersihan-ob.md) |

---

## SOP Living Documentation (Wajib Saat Ada Perubahan atau Perbaikan)

Setiap file di [docs/modules/](modules/01-autentikasi-sesi-dan-profil.md) memiliki bagian standar `## 6. Riwayat Perubahan & Perbaikan`. Apabila pengembang maupun coding agent memperbaiki bug, menyempurnakan fitur, atau menambah fungsionalitas:

1. **Baca Spesifikasi Terlebih Dahulu**: Buka berkas modul `docs/modules/XX-*.md` yang berkaitan sebelum mengubah kode agar kontrak API, aturan validasi, dan perilaku offline tidak terlanggar.
2. **Perbarui Spesifikasi Jika Berubah**: Jika perilaku fitur, endpoint, screen, model Freezed, penyimpanan lokal, atau test berubah, mutakhirkan seksi `2` sampai `5` di file modul terkait.
3. **Tambahkan Entri Riwayat Baru**: Tambahkan **1 baris baru di paling atas** tabel `## 6. Riwayat Perubahan & Perbaikan` pada file modul terkait menggunakan format:
   ```markdown
   | YYYY-MM-DD | `Fix`/`Feat`/`Refactor`/`Perf`/`Security`/`Docs` | Ringkasan perubahan & dampaknya | `<commit / file>` |
   ```
4. **Catat Rilis Lintas Modul**: Jika perubahan memengaruhi lebih dari satu modul atau merupakan rilis baru, tambahkan pula entri di bagian teratas [CHANGELOG.md](CHANGELOG.md).
5. **Lindungi Catatan Rilis & Dokumen Historis**: Jangan mengubah file di [docs/releases/](releases/RELEASE-NOTES-IBADAH.md) (termasuk gambar PNG di dalamnya), [`PRDFlutter.md`](../PRDFlutter.md), atau [`Halo APU.md`](../Halo%20APU.md) kecuali diminta eksplisit.

---

## Perintah Pengembangan & Pengujian Lokal

```bash
# Mengunduh dependensi dan menganalisis kode statis
flutter pub get
flutter analyze

# Menjalankan seluruh unit & widget test
flutter test

# Regenerasi model Freezed / JSON Serializable setelah mengubah domain model
dart run build_runner build --delete-conflicting-outputs

# Menjalankan aplikasi lokal mode staging atau production
flutter run --flavor staging --dart-define=FLAVOR=staging
flutter run --flavor production --dart-define=FLAVOR=production
```
