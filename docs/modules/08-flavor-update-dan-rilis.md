# Modul 08 — Konfigurasi Flavor, In-App Auto-Update & Pipeline Rilis

> **Kode Modul:** `MOB-08`  
> **Cakupan Peran:** Developer / Maintainer & Seluruh Pengguna (Auto-Update)  
> **Terakhir Diperbarui:** 2026-12-16  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini mengatur pemisahan lingkungan **Staging** dan **Production** melalui `--dart-define` / build flavor, sistem pembaruan aplikasi di dalam aplikasi (*In-App Auto-Update*) beserta verifikasi integritas SHA-256, serta alur build & rilis APK Android melalui GitHub Actions. Untuk panduan langkah-langkah build dan publikasi operasional, lihat [`docs/build-and-release.md`](../build-and-release.md).

---

## 2. Daftar Fitur & Perilaku

### 2.1 Flavor & Konfigurasi Lingkungan (`AppFlavor`, `FlavorConfig`, `ApiConfig`)
- Menentukan lingkungan runtime melalui konstanta compile-time `--dart-define`:
  - `APP_FLAVOR` (`staging` | `production`, default `production`),
  - `APP_VERSION`, `APP_BUILD_NUMBER`, `API_URL`, `WEB_URL`.
- **`FlavorConfig`**:
  - Memetakan `staging` ke `https://dev.haloapu.id/api` dan `production` ke `https://haloapu.apudev.id/api`, beserta `releaseChannel` terpisah (`staging` vs `production`).
  - Pada `HaloApuApp` (`lib/main.dart`), mode `staging` otomatis membungkus `MaterialApp` dengan pita `Banner` bertuliskan **`STAGING`** agar penguji tidak keliru membedakan dengan aplikasi produksi.
- **`ApiConfig`**: Menyediakan URL dasar API aktif dan resolver URL aset/lampiran relatif dari backend.

### 2.2 In-App Auto-Update (`AppUpdateService`, `AppReleaseModel`, `AppUpdateDialog`)
- **Pengecekan Versi (`AppUpdateService.checkForUpdate`)**:
  - Membaca informasi build aktual melalui `PackageInfo` (dengan fallback `FlavorConfig`) via `getCurrentVersionInfo()`.
  - Mengirim `GET /api/app-version?platform={android|ios}&channel={releaseChannel}` (dengan header Bearer opsional dan batas waktu `_checkTimeout`).
  - Membandingkan `release.channel` dengan `channel` aktif agar rilis staging dan produksi tidak saling menimpa, serta membandingkan `release.buildNumber > current.buildNumber`.
  - Seluruh pembaruan bersifat **opsional** (`isForceUpdate = false` — tidak pernah memblokir penggunaan aplikasi).
  - Menahan prompt otomatis selama **24 jam** bila pengguna memilih *Nanti Saja* (`dismissUpdate(buildNumber)`), sementara pengecekan manual (`manual: true`, misalnya dari Pengaturan atau notifikasi rilis) selalu menampilkan hasil/snackbar status terbaru.
- **Dialog & Pemasangan (`AppUpdateDialog`, `_UpdateDialogPhase`)**:
  - Mengelola fase `prompt` -> `downloading` (progres real-time) -> `verifying` -> `readyToInstall` -> `error`.
  - Menggunakan flag `_isDialogOpen` agar dialog pembaruan tidak terbuka ganda, serta mendukung fallback pembukaan tautan via browser (`openDownloadInBrowser`).

### 2.3 Pemeliharaan Cache APK & Pipeline Build
- `AppUpdateService.cleanupOldApks(currentBuildNumber: ...)` otomatis menghapus file `.part` yang tidak selesai maupun APK terunduh untuk `buildNumber <= currentBuildNumber`, sekaligus mempertahankan file APK terverifikasi untuk versi lebih baru (misalnya ketika pengguna sempat dialihkan ke pengaturan izin Android *Install unknown apps*).
- Pembuatan build APK lokal dan CI/CD mengikuti `.github/workflows/build.yml`, `android/app/build.gradle.kts`, `run_staging.{bat,sh}`, dan `run_production.{bat,sh}` seperti dirinci pada [`docs/build-and-release.md`](../build-and-release.md).

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Validasi Allowlist Host HTTPS (`AppUpdateService.isAllowedDownloadUrl`)**:
  - Hanya mengizinkan skema `https` tanpa kredensial URL (`userInfo` kosong) dari host tepercaya: `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com`, `releases.githubusercontent.com`, subdomain `*.githubusercontent.com`, serta host yang sama dengan `FlavorConfig.webUrl`.
  - Validasi dilakukan **dua kali**: sebelum mengunduh dan setelah unduhan selesai (`response.realUri`, maks 5 redirect) untuk mencegah *open redirect* ke host berbahaya.
- **Verifikasi Kriptografi SHA-256 Streaming (`computeFileSha256`)**:
  - Untuk target **Android**, field `release.sha256` **wajib** berupa hex 64 karakter (`^[a-f0-9]{64}$`); jika kosong/tidak valid atau hash APK hasil unduhan tidak cocok, file sementara `.part` langsung dihapus dan melempar `AppUpdateSecurityException`.
  - Hash dihitung secara streaming (`sha256.bind(file.openRead())`) agar hemat memori pada perangkat dengan RAM terbatas.
- **Pemasangan In-Place**: `installApk(filePath)` memanggil `OpenFilex.open(filePath, type: 'application/vnd.android.package-archive')` agar data sesi dan database lokal pengguna tetap terjaga tanpa uninstall manual.

---

## 4. Arsitektur Teknis & Pemetaan Kode

- **Konfigurasi & Flavor**:
  - `lib/core/config/app_flavor.dart` (`AppFlavor`, `FlavorConfig`)
  - `lib/core/config/api_config.dart` (`ApiConfig`)
- **Layanan & Model Update**:
  - `lib/core/services/app_update_service.dart` (`AppUpdateService`, `AppUpdateCheckResult`, `AppUpdateException`, `AppUpdateSecurityException`)
  - `lib/domain/models/app_release_model.dart` (`AppReleaseModel`)
  - `lib/presentation/widgets/app_update_dialog.dart` (`AppUpdateDialog`)
- **Konfigurasi Android & Otomatisasi Rilis**:
  - `android/app/build.gradle.kts`
  - `.github/workflows/build.yml`
  - `run_staging.bat`, `run_staging.sh`, `run_production.bat`, `run_production.sh`
  - Panduan lengkap: [`docs/build-and-release.md`](../build-and-release.md)

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Penyimpanan Lokal**:
  - `SharedPreferences`: timestamp dan `buildNumber` penundaan dialog update (`_dismissedBuildKey`, `_dismissedAtKey`, cooldown 24 jam).
  - Direktori sementara aplikasi (`<tempDir>/updates/`): `haloapu-{buildNumber}.apk` dan `.part`.
- **Test Terkait**:
  - `test/app_staging_launch_test.dart`
  - `test/core/config/app_flavor_test.dart`
  - `test/core/services/app_update_service_test.dart`
  - `test/presentation/widgets/app_update_dialog_test.dart`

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
| 2026-12-16 | `Docs` | Dokumentasi awal modul Konfigurasi Flavor, In-App Auto-Update & Pipeline Rilis mobile berdasarkan codebase aktual. | `docs/modules/08-flavor-update-dan-rilis.md` |
