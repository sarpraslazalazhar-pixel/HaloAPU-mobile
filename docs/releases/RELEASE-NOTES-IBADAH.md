# Pembaruan Fitur Halo APU: Sapaan Otomatis & Modul Ibadah (Mobile & Web — User & Admin)

Pembaruan ini menghadirkan sapaan waktu otomatis serta modul **Ibadah** (**Jadwal Shalat Kemenag RI**, **Dzikir Pagi & Petang susunan Ustadz Yazid bin Abdul Qadir Jawas**, dan **Al-Qur'an Digital**) secara seragam di **Mobile Flutter (`HaloAPU-mobile`)** dan **Web (`HaloAPU`)** untuk akun **User** maupun **Admin**.

> Ringan & hemat kapasitas: **0 dependency baru**, **0 tabel database baru**, Dzikir berjalan **100% offline**, jadwal shalat auto-prune maksimal **2 bulan**, progres dzikir hanya menyimpan **1 tanggal aktif**, dan cache Al-Qur'an dibatasi **LRU maksimal 15 surah** beserta tombol bersihkan cache.

---

## Ringkasan Fitur Baru

- **Sapaan Otomatis Sesuai Waktu (Mobile & Web User)**
  - Menampilkan sapaan waktu lokal perangkat (`Selamat pagi` `04:00–10:59`, `Selamat siang` `11:00–14:59`, `Selamat sore` `15:00–17:59`, `Selamat malam` `18:00–03:59`) yang otomatis terbarui saat pergantian jam maupun saat aplikasi kembali aktif.
- **Kartu Ibadah di Beranda & Sidebar (User & Admin)**
  - Ringkasan waktu shalat berikutnya, hitung mundur real-time, kota aktif Kemenag RI, dan 3 pintasan utama (**Jadwal Shalat**, **Dzikir Pagi & Petang**, **Al-Qur'an**) di Dasbor User & Dasbor Admin Mobile serta Web (ditambah akses menu dari sidebar Web User & Web Admin).
- **Jadwal Shalat Kemenag RI**
  - Jadwal shalat harian & bulanan (`api.myquran.com/v2`), pemilihan kota/kabupaten se-Indonesia (default Kota Jakarta) dengan fallback daftar kota populer saat offline, tanggal Masehi & Hijriah, serta penyorotan waktu shalat berikutnya.
- **Dzikir Pagi & Petang — Susunan Ustadz Yazid bin Abdul Qadir Jawas**
  - Memuat lengkap **22 bacaan autentik** (*Pustaka Imam Asy-Syafi'i*) dengan teks Arab berharakat, transliterasi Latin, terjemahan Indonesia, takhrij hadits, faedah, serta pemisahan lafaz Pagi vs Petang (100% offline).
  - **Tasbih Interaktif Anti-Jenuh**: cincin progres & animasi 7 butir tasbih vektor, ketuk kartu bacaan atau lingkaran tasbih, shortcut keyboard di Web (`Spasi`/`Enter` & panah `←`/`→`), umpan balik getar bertingkat/milestone, tombol cepat **Hitung Jari**, **Auto-Next**, chip loncat nomor, dan pengatur ukuran huruf `Aa`.
- **Al-Qur'an Digital**
  - Daftar 114 surah (`equran.id/api/v2`), pencarian surah instan, kaidah Basmalah mushaf (QS. Al-Fatihah & QS. At-Taubah), fitur **Terakhir Dibaca**, **Penanda Ayat (Bookmark)**, salin ayat, serta pengaturan tampilan huruf Arab, Latin, & Terjemahan.

---

## Tangkapan Layar — Mobile App (`HaloAPU-mobile`)

| Beranda User | Beranda Admin | Jadwal Shalat |
| :---: | :---: | :---: |
| ![Mobile Beranda User](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU-mobile/main/docs/releases/ibadah/ss_mobile_user_dashboard.png) | ![Mobile Beranda Admin](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU-mobile/main/docs/releases/ibadah/ss_mobile_admin_dashboard.png) | ![Mobile Jadwal Shalat](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU-mobile/main/docs/releases/ibadah/ss_mobile_shalat.png) |

| Dzikir Pagi & Petang | Daftar Surah Al-Qur'an | Baca Surah Al-Kahfi |
| :---: | :---: | :---: |
| ![Mobile Dzikir Pagi Petang](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU-mobile/main/docs/releases/ibadah/ss_mobile_dzikir.png) | ![Mobile Daftar Surah](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU-mobile/main/docs/releases/ibadah/ss_mobile_quran.png) | ![Mobile Baca Surah](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU-mobile/main/docs/releases/ibadah/ss_mobile_quran_surah.png) |

---

## Tangkapan Layar — Web App (`HaloAPU`)

| Dasbor User | Dasbor Admin |
| :---: | :---: |
| ![Web Dasbor User](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU/main/docs/releases/ibadah/ss_web_user_dashboard.png) | ![Web Dasbor Admin](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU/main/docs/releases/ibadah/ss_web_admin_dashboard.png) |

| Jadwal Shalat Kemenag RI | Dzikir Pagi & Petang (Ust. Yazid Jawas) |
| :---: | :---: |
| ![Web Jadwal Shalat](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU/main/docs/releases/ibadah/ss_web_shalat.png) | ![Web Dzikir Pagi Petang](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU/main/docs/releases/ibadah/ss_web_dzikir.png) |

| Daftar 114 Surah Al-Qur'an | Baca Surah Al-Kahfi |
| :---: | :---: |
| ![Web Daftar Surah](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU/main/docs/releases/ibadah/ss_web_quran.png) | ![Web Baca Surah](https://raw.githubusercontent.com/sarpraslazalazhar-pixel/HaloAPU/main/docs/releases/ibadah/ss_web_quran_surah.png) |

---

## Ringkasan Verifikasi

- **Mobile (`HaloAPU-mobile` — commit `2797227`)**:
  - `flutter analyze`: `No issues found!`
  - `flutter test --no-pub`: `164/164 tests passed`
- **Web (`HaloAPU` — commit `df9dc75`)**:
  - `npx tsc --noEmit`: lolos (`exit 0`)
  - `npx oxlint` (seluruh file Ibadah & file yang diubah): `0 warnings, 0 errors`
  - `npm run build`: `vite build` berhasil dengan *code-splitting* halaman Ibadah
  - `php artisan test --filter=IbadahRoutesTest`: `3 passed, 78 assertions`
