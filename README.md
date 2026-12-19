# Gattaper

App koleksi anime (manga/manhwa/manhua menyusul) bergaya Aniyomi/Tachiyomi.
Flutter (Dart), target Android (APK) dan Windows.

## Fitur

- **Koleksi**: favorit anime, cari judul atau genre, urutkan, seleksi tahan lama (gaya Tachiyomi),
  perbarui episode baru, jumlah kolom grid 2/3/4.
- **Riwayat**: tontonan per tanggal dengan progres tiap episode, hapus lewat mode seleksi.
- **Terbaru**: episode baru dari anime di Koleksi, dengan notif angka di navigasi.
- **Cari**: pencarian AniList, filter genre, urutan hasil, daftar "Baru update" dari Otakudesu.
- **Detail anime**: cover (klik untuk memperbesar), info, genre yang bisa diklik, daftar episode.
- **Tonton**: pemutar di dalam app, progres tersimpan, lanjut dari menit terakhir.
- **Tema**: terang, gelap, atau ikut sistem.
- **Manga/Hwa/Hua**: tab sudah ada di Koleksi dan Riwayat, sumber datanya belum.

## Sumber data

| Untuk | Sumber |
|---|---|
| Cari, detail, genre, jadwal tayang | AniList |
| Daftar episode | Jikan |
| Streaming dan download | Otakudesu, di-scrape langsung di dalam app (paket `html`), tanpa server |

Alamat Otakudesu ada di `lib/services/sources/otakudesu_scraper.dart` (`kOtakudesuBase`).
Kalau domainnya ganti, ubah di situ.

## Struktur

```
lib/
  main.dart            titik masuk
  theme.dart           warna (GColors) dan tema terang/gelap
  data/                model data
  state/               AppStore (koleksi, tema, pengaturan), WatchStore (riwayat), SearchModel
  services/            http, cache, dan sources/ (AniList, Jikan, Otakudesu, dll.)
  screens/             halaman: koleksi, riwayat, terbaru, cari, profil, detail, tonton
  widgets/             komponen: kartu, navigasi, grid, seleksi, hasil pencarian
backend/               scraper Express lama, tidak dipakai lagi
```

## Warna

| Peran | Gelap | Terang |
|---|---|---|
| Latar | `#16181D` | `#F6F8FC` |
| Permukaan | `#1E2128` | `#EDF0F6` |
| Permukaan tinggi | `#262A33` | `#E3E7EF` |
| Garis | `#2F343E` | `#D5DAE3` |
| Teks utama | `#E6E8EC` | `#1A1D23` |
| Teks sekunder | `#A0A6B2` | `#5B6270` |
| Nonaktif | `#6B7280` | `#9AA1AE` |
| Aksen | `#8AB4F8` | `#1A73E8` |
| Pill aktif | `#2A3A57` | `#D6E4FB` |

Font: Plus Jakarta Sans.

## Menjalankan

```
git clone https://github.com/heriii1901-blip/Gattaperr.git
cd Gattaperr
flutter pub get
flutter run -d windows     # atau pilih HP lewat: flutter devices
```

## Catatan build

- **Windows**: butuh NuGet, dan `windows/CMakeLists.txt` perlu patch kecil untuk `flutter_inappwebview`.
- **Android**: `flutter_inappwebview_android` 1.1.3 belum cocok dengan Android Gradle Plugin 9.
  Patch lokal di cache pub: di `android/build.gradle` paket itu, ganti `proguard-android.txt`
  menjadi `proguard-android-optimize.txt` (2 tempat). Patch hilang kalau paket diunduh ulang.
- Build release Android bisa kena error ProGuard karena `android/build.gradle.kts` memindahkan
  folder build. Build debug aman.

## Catatan

- Pencocokan judul Otakudesu dan AniList memakai kemiripan kata, jadi judul yang beda jauh bisa meleset.
- Repo ini hanya berisi kerangka kode. Jangan taruh token atau kunci rahasia di sini.
