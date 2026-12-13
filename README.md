# Gattaper

App koleksi anime, video, dan foto (gaya Aniyomi/Tachiyomi). Flutter (Dart), target Android dan Windows.

Repo ini cuma berisi kerangka kode. File rahasia (token, kunci) TIDAK ada di sini:
`lib/config.dart` sengaja di-ignore, nanti dibuat lokal dari `lib/config.example.dart`.

## Menjalankan

```
flutter create --org com.heri --project-name gattaper --platforms android,windows .
flutter pub add google_fonts
flutter run -d windows
```

`flutter create .` hanya melengkapi folder platform (android, windows) dan `pubspec.yaml`
yang belum ada, file yang sudah ada tidak ditimpa. Hapus `test/widget_test.dart` kalau muncul merah.
