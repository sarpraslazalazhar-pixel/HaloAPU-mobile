# Panduan Build, Flavor, Signing & Pipeline Rilis

> **Terakhir Diperbarui:** 2026-12-16  
> **Lingkup:** Konfigurasi Flavor (`staging`/`production`), Build Lokal Android/iOS, Signing Keystore, Firebase Config, dan GitHub Actions CI/CD

---

## 1. Flavor Aplikasi (`lib/core/config/app_flavor.dart` & `android/app/build.gradle.kts`)

Aplikasi menggunakan dua *product flavor* pada dimensi `environment`:

| Parameter | `staging` *(default)* | `production` |
| :--- | :--- | :--- |
| **`FLAVOR` dart-define** | `staging` | `production` |
| **Android `applicationId`** | `id.haloapu.mobile.staging` | `id.haloapu.mobile` |
| **Nama Aplikasi (`app_name`)** | `Halo APU Staging` | `Halo APU` |
| **Base URL API (`FlavorConfig.baseUrl`)** | `https://dev.haloapu.id/api` | `https://haloapu.apudev.id/api` |
| **Web URL (`FlavorConfig.webUrl`)** | `https://dev.haloapu.id` | `https://haloapu.apudev.id` |
| **Release Channel (`/api/app-version`)** | `staging` | `production` |
| **Banner UI Staging** | Aktif (`BannerLocation.topEnd`) | Nonaktif |

Variabel `--dart-define` tambahan yang didukung `FlavorConfig`:
- `FLAVOR=staging|production`
- `BASE_URL=<url_api_kustom>` *(override opsional untuk pengujian lokal)*
- `WEB_URL=<url_web_kustom>`
- `APP_VERSION=<x.y.z>` *(default `'1.1.0'`)*
- `APP_BUILD_NUMBER=<int>` *(default `0`, otomatis di-override oleh `PackageInfo.fromPlatform()` bila terpasang)*

---

## 2. Menjalankan & Mem-build Secara Lokal

### Skrip Cepat Development
- **Staging**: `run_staging.bat` (Windows) atau `./run_staging.sh` (Linux/macOS) — menjalankan `flutter run --flavor staging --dart-define=FLAVOR=staging`
- **Production**: `run_production.bat` (Windows) atau `./run_production.sh` (Linux/macOS) — menjalankan `flutter run --flavor production --dart-define=FLAVOR=production`

### Perintah Build Rilis Android
```bash
# APK Staging
flutter build apk --flavor staging --dart-define=FLAVOR=staging --release

# APK Production
flutter build apk --flavor production --dart-define=FLAVOR=production --release

# App Bundle (AAB) Production untuk Play Store
flutter build appbundle --flavor production --dart-define=FLAVOR=production --release
```

---

## 3. Android Release Signing & ProGuard

Agar pengguna dapat melakukan **pembaruan in-place** (*In-App Update* tanpa harus *uninstall* APK lama), penandatanganan rilis harus selalu memakai sertifikat keystore yang sama (`android/app/build.gradle.kts`):

- File properti signing dibaca dari `android/key.properties` (`storePassword`, `keyPassword`, `keyAlias`, `storeFile`).
- Jika `android/key.properties` ada, build `release` memakai `signingConfigs.getByName("release")`; jika tidak ada, Gradle jatuh ke `debug` signing (tidak cocok untuk publikasi rilis).
- Build `release` mengaktifkan R8/ProGuard (`isMinifyEnabled = true`, `isShrinkResources = true`) dengan aturan di `android/app/proguard-rules.pro`.

---

## 4. Konfigurasi Firebase per Flavor

Plugin Google Services (`com.google.gms.google-services`) membaca berkas konfigurasi per flavor:
- `android/app/src/staging/google-services.json`
- `android/app/src/production/google-services.json`

Pada pipeline CI, berkas tersebut dapat dipertahankan dari repositori atau ditimpa dari GitHub Secrets `GOOGLE_SERVICES_STAGING_BASE64` dan `GOOGLE_SERVICES_PRODUCTION_BASE64`.

---

## 5. Pipeline GitHub Actions (`.github/workflows/build.yml`)

Workflow berjalan pada `push` ke `main`/`master`, tag `v*`, `pull_request` ke `main`/`master`, dan `workflow_dispatch` (`build_target`: `android`/`ios`/`all`, `publish_release`: boolean).

### Langkah Job `build-android` (`ubuntu-24.04`, Flutter `3.47.7`, Java `17`)
1. `flutter pub get`, `flutter analyze`, dan `flutter test` wajib lulus sebelum build.
2. Mengonfigurasi `android/app/upload-keystore.jks` dan `android/key.properties` dari secrets:
   - `ANDROID_KEYSTORE_BASE64`
   - `ANDROID_STORE_PASSWORD`
   - `ANDROID_KEY_PASSWORD`
   - `ANDROID_KEY_ALIAS`
   *(Wajib tersedia bila trigger tag `v*` atau `publish_release == true`; workflow langsung gagal jika secret tidak ada.)*
3. Mengekstrak `APP_VERSION` dari `pubspec.yaml` dan menghitung `BUILD_NUMBER=$((10 + GITHUB_RUN_NUMBER))` agar nomor build selalu meningkat monoton.
4. Mem-build APK Staging, APK Production, dan AAB Production dengan `--dart-define=APP_VERSION` dan `--dart-define=APP_BUILD_NUMBER`.
5. Menghitung checksum **SHA-256** (`sha256sum`) dan mencetak sertifikat signing (`apksigner verify --print-certs` / `keytool`) ke `release-assets/checksums-sha256.txt`.
6. Mengunggah artifact (`android-apk-staging`, `android-apk-production`, `android-bundle-production`, `release-checksums`).
7. Jika tag `v*` atau `publish_release == true`:
   - Mempublikasikan GitHub Release berisi APK Production, APK Staging, dan `checksums-sha256.txt`.
   - Mengirim metadata rilis (`platform`, `channel`, `version_name`, `build_number`, `download_url`, `sha256`, `file_size_bytes`, `is_active: false`) ke webhook Laravel (`/api/internal/app-releases`) menggunakan secret `APP_RELEASE_WEBHOOK_URL`, `APP_RELEASE_STAGING_WEBHOOK_URL`, dan header `X-Release-Token` (`APP_RELEASE_WEBHOOK_SECRET`).
8. Membersihkan file sementara `upload-keystore.jks` dan `key.properties` (`if: always()`).

### Langkah Job `build-ios` (`macos-15`)
- Menjalankan `pod install` lalu mem-build unsigned IPA untuk flavor `staging` (`HaloAPU-Staging-iOS-unsigned.ipa`) dan `production` (`HaloAPU-Production-iOS-unsigned.ipa`) dan mengunggahnya sebagai artifact.
