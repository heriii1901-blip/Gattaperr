# Gattaper

App koleksi anime dan manga/manhwa/manhua bergaya Aniyomi/Tachiyomi, plus pencarian video dan foto.
Flutter (Dart), target Android (APK) dan Windows.

## Fitur

### Umum

- **Koleksi**: favorit, cari judul atau genre, urutkan, seleksi tahan lama (gaya Tachiyomi), perbarui episode baru.
- **Kategori**: tambah, ganti nama, hapus, dan atur urutan tab Koleksi (Profil → Pengaturan → Kategori).
  Masukkan judul lewat tombol kategori di halaman detail atau tahan tombol favorit.
- **Riwayat**: tontonan per tanggal dengan progres tiap episode, hapus lewat mode seleksi.
- **Terbaru**: rilisan baru dari judul di Koleksi, dengan notif angka di navigasi.
- **Cari**: tab Anime, Manga, Video, dan Foto. Sebelum mengetik, tab Anime dan Manga langsung menampilkan rilisan terbaru.
  Ada filter genre, urutan hasil, dan pilihan sumber manga.
- **Tampilan**: tema terang, gelap, atau ikut sistem, serta jumlah kolom (2 sampai 5) untuk Koleksi dan Cari.
- **Profil**: nama dan foto yang bisa diedit.

### Anime

- Detail: cover (klik untuk memperbesar), info, genre yang bisa diklik, daftar Eps yang langsung tampil.
- Tombol **Mulai/Lanjut** melayang, dan urutan Eps (terbaru atau terlama) tersimpan.
- Pemutar dengan kontrol sendiri: play/pause, maju/mundur 10 detik (tombol atau ketuk dua kali),
  Eps sebelumnya dan berikutnya, layar penuh mendatar.
- Progres tersimpan, lanjut dari menit terakhir, dan otomatis pindah ke Eps berikutnya saat selesai.
- Eps yang sudah dibuka berwarna abu.
- Pilihan "Stream 1, 2, 3", kualitas, dan link download (kalau sumbernya menyediakan).

### Manga/Hwa/Hua

- Halaman judul: pengarang, artis, status, sumber, favorit, dan buka di web.
  Pengarang dan artis belum tentu terisi di semua sumber.
- Mode baca: kiri ke kanan, kanan ke kiri, atas-bawah, webtoon, dan webtoon berjarak.
- Chapter menyambung otomatis, cubit untuk zoom, gulir otomatis, dan daftar chapter di dalam pembaca.
- Pengaturan pembaca: ukuran gambar, jarak pinggir, zona ketuk, warna latar, rotasi, redupkan layar,
  layar penuh, nomor halaman, potong pinggiran kosong, hitam putih, dan balik warna.

### Filter genre per sumber

| Sumber | Genre yang bisa dipilih sekaligus |
|---|---|
| MangaDex, Shinigami, Kiryuu, VoraToon | Lebih dari satu |
| Komiku | Maksimal 2 |
| KomikAV | 1 (tidak berlaku saat mencari dengan kata kunci) |

### Backup

- Isi backup: nama, foto profil, Koleksi, progres tonton dan baca, serta pengaturan.
- Backup dan restore manual ke file JSON yang lokasinya dipilih sendiri.
- **Android**: bisa membuat atau menyambungkan satu file backup pilihan sendiri yang diperbarui otomatis.
- Backup otomatis saat app ditutup atau masuk latar belakang (2 versi terakhir).
  Di Android lokasinya `Android/data/<nama paket>/files/backup` dan **ikut terhapus kalau app di-uninstall**,
  jadi tetap sambungkan file backup atau buat backup manual untuk cadangan permanen.

## Sumber data

| Untuk | Sumber |
|---|---|
| Anime: cari, detail, genre, jadwal tayang, rilisan terbaru | AniList |
| Daftar episode | Jikan |
| Streaming dan download | Otakudesu, lalu Animasu, lalu Anime-Indo (urutan prioritas) |
| Manga/Hwa/Hua | MangaDex, Shinigami, Komiku, Kiryuu, KomikAV, VoraToon |
| Video | Dailymotion, PeerTube, Wikimedia Commons |
| Foto | Wallhaven, Openverse, Wikimedia Commons |

Semua diambil langsung dari dalam app, tanpa server sendiri.
Situs manga bisa dimatikan atau diganti domainnya lewat Profil → Pengaturan.
Alamat bawaan tiap situs ada di berkasnya masing-masing di `lib/services/sources/`
(contoh: `kOtakudesuBase` di `otakudesu_scraper.dart`). Untuk situs anime, kalau domainnya ganti, ubah di situ.

## Struktur

```
lib/
  main.dart            titik masuk
  theme.dart           warna (GColors) dan tema terang/gelap
  data/                model data
  state/               AppStore, WatchStore, ReadStore, CategoryStore, ReaderPrefs, SearchModel
  services/            http, cache, backup, dan sources/ (anime dan manga)
  screens/             halaman: koleksi, riwayat, terbaru, cari, profil, pengaturan, kategori, detail, tonton, pembaca
  widgets/             komponen: kartu, navigasi, grid, seleksi, hasil pencarian
backend/               scraper Express lama, tidak dipakai lagi
```

## Warna

| Peran | Gelap | Terang |
|---|---|---|
| Latar | `#16181D` | `#E8EAEF` |
| Permukaan | `#1E2128` | `#DDE0E7` |
| Permukaan tinggi | `#262A33` | `#D0D4DD` |
| Garis | `#2F343E` | `#BCC2CE` |
| Teks utama | `#E6E8EC` | `#1B1E26` |
| Teks sekunder | `#A0A6B2` | `#4F5666` |
| Nonaktif | `#6B7280` | `#8A91A0` |
| Aksen | `#8AB4F8` | `#2756BF` |
| Pill aktif | `#2A3A57` | `#C5D3F2` |

Font: Inter.

## Menjalankan

```
git clone https://github.com/heriii1901-blip/Gattaperr.git
cd Gattaperr
flutter pub get
flutter run -d windows     # atau pilih HP lewat: flutter devices
```

## Tampilan HP di Windows

Saat `flutter run -d windows` (mode debug), app tampil dalam bingkai seukuran HP (360 × 780).
Ukurannya bisa diubah di `lib/main.dart`. Build release tidak memakai bingkai.

## Catatan build

- **Windows**: butuh NuGet, dan `windows/CMakeLists.txt` perlu patch kecil untuk `flutter_inappwebview`.
- **Android**: `flutter_inappwebview_android` 1.1.3 belum cocok dengan Android Gradle Plugin 9.
  Patch lokal di cache pub: di `android/build.gradle` paket itu, ganti `proguard-android.txt`
  menjadi `proguard-android-optimize.txt` (2 tempat). Patch hilang kalau paket diunduh ulang.
- Build release Android bisa kena error ProGuard karena `android/build.gradle.kts` memindahkan
  folder build. Build debug aman.

## Catatan

- Pencocokan judul situs streaming dan AniList memakai kemiripan kata dan nomor season, jadi judul yang beda jauh bisa meleset.
- Repo ini hanya berisi kerangka kode. Jangan taruh token atau kunci rahasia di sini.

## Lisensi

Kode Gattaper memakai [lisensi MIT](LICENSE).

- Folder `backend/` berasal dari scraper lama dan punya [lisensinya sendiri](backend/LICENSE).
- Font Inter punya lisensi terpisah (SIL Open Font License).
- Lisensi ini hanya untuk kode. Anime, manga, gambar, dan data dari situs sumber tetap milik pemiliknya masing-masing.
