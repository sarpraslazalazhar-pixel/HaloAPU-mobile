# CLAUDE.md — Panduan Kerja Claude & Coding Agent Halo APU Mobile

Panduan lengkap repositori **Halo APU Mobile** didefinisikan pada [`AGENTS.md`](AGENTS.md) dan seluruh indeks dokumentasi berada di [`docs/README.md`](docs/README.md). Ikuti seluruh aturan di bawah ini sebagai instruksi wajib saat bekerja di repositori ini.

## Konteks Singkat & Perintah Inti

- **Aplikasi**: Halo APU Mobile (`halo_apu_mobile`, Flutter `3.47.7` / Dart `>=3.8.0 <4.0.0`, Riverpod `^2.4.9`, go_router `^12.1.1`, Dio `^5.11.0`, Freezed `^3.1.0`, Hive `^2.2.3`).
- **Arsitektur Sistem**: [`docs/architecture.md`](docs/architecture.md) (4 layer `core`/`data`/`domain`/`presentation`, offline-first SWR `CacheService`, antrean offline `PendingTicketService`, autentikasi Sanctum + Lock Device + Biometrik, serta fallback WorkManager native Android).
- **Build, Flavor & Rilis**: [`docs/build-and-release.md`](docs/build-and-release.md) *(flavor `staging` / `production`, Android release keystore, dan GitHub Actions CI/CD)*.
- **Verifikasi Kode**:
  - Static analysis & lint: `flutter analyze`
  - Unit & widget tests: `flutter test`
  - Regenerasi Freezed/JSON: `dart run build_runner build --delete-conflicting-outputs`

## Daftar Dokumentasi Fitur per Modul (`docs/modules/`)

- [`MOB-01` — Autentikasi, Sesi, Biometrik & Manajemen Profil](docs/modules/01-autentikasi-sesi-dan-profil.md)
- [`MOB-02` — Tiketing, Lampiran Dokumen, Diskusi & Antrean Offline](docs/modules/02-tiketing-lampiran-dan-offline.md)
- [`MOB-03` — Live Monitor, Booking Ruangan/Kendaraan & Peminjaman Alat](docs/modules/03-monitor-booking-dan-peminjaman-alat.md)
- [`MOB-04` — Dasbor Operasional User/Admin & Rating CSAT](docs/modules/04-dasbor-dan-csat.md)
- [`MOB-05` — Notifikasi In-App, FCM & Background Worker Android](docs/modules/05-notifikasi-fcm-dan-worker.md)
- [`MOB-06` — Fitur Ibadah (Jadwal Shalat, Dzikir & Al-Qur'an Digital)](docs/modules/06-fitur-ibadah.md)
- [`MOB-07` — Ketahanan Jaringan, Cache Offline, Navigasi & UI Inti](docs/modules/07-offline-cache-dan-ui-inti.md)
- [`MOB-08` — Flavor Aplikasi, In-App Update SHA-256 & Pipeline Rilis](docs/modules/08-flavor-update-dan-rilis.md)

## Aturan Wajib: Perbarui Dokumentasi Modul Saat Ada Perbaikan / Fitur Baru

1. **Sebelum mengedit kode**: Baca file [`docs/modules/XX-*.md`](docs/README.md#daftar-modul-halo-apu-mobile) terkait dan [`AGENTS.md`](AGENTS.md).
2. **Setelah selesai melakukan perbaikan (`Fix`), fitur (`Feat`), atau refactor (`Refactor`/`Security`/`Perf`)**:
   - Mutakhirkan seksi `2`–`5` pada file modul terkait jika ada perubahan screen, route, provider, model, service/repository, penyimpanan lokal, atau test.
   - **Tambahkan entri baru di PALING ATAS tabel `## 6. Riwayat Perubahan & Perbaikan`** pada file modul `docs/modules/XX-*.md` yang disentuh (format `Tanggal | Tipe | Ringkasan Perubahan & Perbaikan | Referensi`).
   - Tambahkan pula entri ringkas pada [`docs/CHANGELOG.md`](docs/CHANGELOG.md) jika perubahan bersifat lintas modul atau rilis baru.
3. **Jangan ubah catatan rilis & dokumen awal**: Biarkan [`docs/releases/RELEASE-NOTES-IBADAH.md`](docs/releases/RELEASE-NOTES-IBADAH.md) (beserta `.png` di `docs/releases/ibadah/`), [`PRDFlutter.md`](PRDFlutter.md), dan [`Halo APU.md`](Halo%20APU.md) tetap apa adanya kecuali diminta secara khusus.
