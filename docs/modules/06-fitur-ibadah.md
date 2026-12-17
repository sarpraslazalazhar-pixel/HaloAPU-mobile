# Modul 06 — Fitur Ibadah (Jadwal Shalat, Dzikir & Al-Qur'an)

> **Kode Modul:** `MOB-06`  
> **Cakupan Peran:** User (Pengaju), Admin / Operator / Koordinator / Super Admin  
> **Terakhir Diperbarui:** 2026-12-16  
> **Status:** Aktif

---

## 1. Ringkasan & Tujuan

Modul ini menyediakan pendamping ibadah harian di dalam aplikasi mobile HaloAPU yang mencakup Jadwal Shalat dengan hitung mundur waktu berikutnya, Dzikir Pagi & Petang beserta tasbih interaktif 100% offline, serta Al-Qur'an Digital dengan penanda (*bookmark*), riwayat terakhir dibaca, dan cache surah offline berbasis LRU.

> **Catatan Rilis Historis:** Rincian rilis perdana modul ini tercatat pada dokumen historis [`docs/releases/RELEASE-NOTES-IBADAH.md`](../releases/RELEASE-NOTES-IBADAH.md) *(jangan ubah berkas historis tersebut)*.

---

## 2. Daftar Fitur & Perilaku

### 2.1 Jadwal Shalat (`/ibadah/shalat`)
- **`PrayerScheduleScreen` & `CityPickerSheet` (`PrayerNotifier`, `PrayerRepository`)**:
  - Pemilihan kota/kabupaten di Indonesia (`PrayerCity`, default `PrayerCity.defaultJakarta`) yang tersimpan permanen di `SharedPreferences`.
  - Mengambil daftar kota (`/sholat/kota/semua`) dan jadwal bulanan (`/sholat/jadwal/{cityId}/{year}/{month}`) melalui `Dio`.
  - Menampilkan jadwal hari ini (`todaySchedule`), besok (`tomorrowSchedule`), tanggal terpilih (`selectedSchedule`), serta penghitungan waktu shalat berikutnya (`nextPrayer` via `schedule.computeNextPrayer(now, tomorrow: tomorrowSchedule)`).
  - Menjalankan timer per menit (`Timer.periodic`) selama layar aktif untuk memperbarui hitung mundur, dan otomatis berhenti saat aplikasi memasuki *background* melalui `WidgetsBindingObserver`.

### 2.2 Dzikir Pagi & Petang + Tasbih Interaktif (`/ibadah/dzikir`)
- **`DzikirScreen` & `InteractiveTasbihBar` (`DzikirNotifier`, `DzikirRepository`)**:
  - Menggunakan aset lokal terbundel `assets/data/dzikir_yazid_jawas.json` (`DzikirItem`) sehingga bekerja penuh secara offline.
  - Pemilihan sesi otomatis berdasarkan jam saat dibuka (`current.hour < 15 ? DzikirPeriod.pagi : DzikirPeriod.petang`) dengan opsi perpindahan Pagi/Petang.
  - Pelacakan hitungan per dzikir (`counts[id]` vs `targetCount`), progres sesi (`sessionProgress`, `isAllCompleted`), feedback haptik berbeda antara ketukan biasa (`selectionClick`), milestone (`lightImpact`), dan selesai (`mediumImpact`), serta opsional *auto-advance* ke dzikir berikutnya setelah jeda `450 ms`.
  - Pengaturan tampilan fleksibel: ukuran font Arab (`arabicFontSize`, default `26.0`), toggle teks Latin (`showLatin`), terjemahan (`showTranslation`), dalil & keutamaan (`showReferenceAndVirtue`), haptik, dan auto-advance.

### 2.3 Al-Qur'an Digital (`/ibadah/quran`, `/ibadah/quran/surah`)
- **`QuranListScreen` & `QuranDetailScreen` (`QuranNotifier`, `QuranRepository`)**:
  - Daftar surah (`/ibadah/quran`) dengan pencarian instan (`filteredSurahs` mencocokkan `namaLatin`, `arti`, `tempatTurun`, maupun nomor surah), tab bookmark, dan kartu **Terakhir Dibaca** (`QuranLastRead`).
  - Pembacaan surah (`/ibadah/quran/surah`) memanggil `/surat/{nomor}` via `Dio` dan menerima parameter `(nomor, namaLatin, initialAyah)` untuk melompat otomatis ke ayat yang ditandai saat dibuka.
  - Menyediakan manajemen cache surah offline (`cachedSurahCount`, `formattedCacheSize`, serta dialog `clearSurahCache()` yang menghapus teks surah offline tanpa menghapus bookmark maupun riwayat terakhir dibaca).
  - Pengaturan tampilan bacaan: ukuran font Arab (`arabicFontSize`, default `26.0`), toggle Latin (`showLatin`), dan terjemahan (`showTranslation`).

---

## 3. Alur Bisnis, Aturan Validasi & Keamanan

- **Strategi Cache & Offline Ibadah**:
  - **Jadwal Shalat**: Daftar kota dan jadwal bulanan di-cache di `CacheService` (Hive) dengan TTL 30 hari, fallback ke *stale cache* bila jaringan gagal, dan daftar kota fallback bawaan lokal di `PrayerRepository` bila belum ada cache sama sekali.
  - **Dzikir**: Sepenuhnya lokal dari aset JSON terbundel; progres/preferensi tidak membutuhkan jaringan.
  - **Al-Qur'an**: Daftar dan detail surah di-cache 30 hari di `CacheService` dengan indeks LRU (*Least Recently Used*) di `SharedPreferences`; jika jaringan gagal dan cache sudah kedaluwarsa, tetap mengambil *stale cache* via `CacheService.getStale(...)`.
- **Hemat Baterai**: `PrayerScheduleScreen` menghentikan `Timer` ketika `AppLifecycleState` menjadi `paused`/`inactive`/`detached` dan menyalakan ulang saat `resumed`.

---

## 4. Arsitektur Teknis & Pemetaan Kode

### Rute Navigasi
| Rute | Layar | Keterangan |
| :--- | :--- | :--- |
| `/ibadah/shalat` | `PrayerScheduleScreen` | Jadwal Shalat & Pilih Kota |
| `/ibadah/dzikir` | `DzikirScreen` | Dzikir Pagi & Petang + Tasbih |
| `/ibadah/quran` | `QuranListScreen` | Daftar Surah, Pencarian, Bookmark |
| `/ibadah/quran/surah` | `QuranDetailScreen` | Detail Ayat & Lompat ke `initialAyah` |

### Repositories, Providers, Models & Assets
- **Repositories**: `lib/data/repositories/{prayer_repository,dzikir_repository,quran_repository}.dart`.
- **Providers**: `lib/presentation/ibadah/providers/{prayer_provider,dzikir_provider,quran_provider}.dart` (`prayerProvider`, `dzikirProvider`, `quranProvider`).
- **Models**: `lib/domain/models/ibadah/{prayer_schedule_model,dzikir_item_model,quran_models}.dart`.
- **Screens, Widgets & Assets**:
  - `lib/presentation/ibadah/shalat/{prayer_schedule_screen.dart,widgets/city_picker_sheet.dart}`
  - `lib/presentation/ibadah/dzikir/{dzikir_screen.dart,widgets/interactive_tasbih_bar.dart}`
  - `lib/presentation/ibadah/quran/{quran_list_screen.dart,quran_detail_screen.dart}`
  - `lib/presentation/dashboard/widgets/ibadah_hub_card.dart` (`IbadahHubCard`)
  - `assets/data/dzikir_yazid_jawas.json`

---

## 5. Konfigurasi, Penyimpanan Lokal & Pengujian

- **Penyimpanan Lokal**:
  - `CacheService` (Hive box cache): daftar kota & jadwal shalat bulanan (TTL 30 hari), daftar surah & detail surah per nomor (TTL 30 hari).
  - `SharedPreferences`: kota shalat terpilih (`_selectedCityPrefsKey`), indeks LRU surah (`_lruIndexPrefsKey`), terakhir dibaca (`_lastReadPrefsKey`), daftar bookmark Al-Qur'an, serta preferensi tampilan Ibadah.
- **Test Terkait**:
  - `test/ibadah/ibadah_data_test.dart`
  - `test/ibadah/ibadah_ui_test.dart`
- **Referensi Tambahan**: [`docs/releases/RELEASE-NOTES-IBADAH.md`](../releases/RELEASE-NOTES-IBADAH.md) *(historis, jangan edit)*.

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
| 2026-12-16 | `Docs` | Dokumentasi awal modul Fitur Ibadah mobile berdasarkan codebase aktual. | `docs/modules/06-fitur-ibadah.md` |
