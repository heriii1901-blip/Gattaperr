import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pengaturan pembaca manga, berlaku untuk semua judul.
class ReaderPrefs extends ChangeNotifier {
  ReaderPrefs._() {
    _load();
  }
  static final ReaderPrefs instance = ReaderPrefs._();

  SharedPreferences? _sp;

  int bg = 0; // 0 hitam, 1 abu, 2 putih
  int tap = 0; // 0 kiri-kanan, 1 bentuk L, 2 kindle, 3 mati
  int orient = 0; // 0 otomatis, 1 potret, 2 lanskap
  int side = 0; // jarak pinggir webtoon dalam persen (0-25)
  double dim = 0; // peredup layar 0-0.7
  bool fitWidth = false; // mode per halaman geser samping
  bool invertTap = false;
  bool fullscreen = true;
  bool showPage = true;
  bool gray = false;
  bool invert = false;
  bool crop = false;
  String mode = 'webtoon'; // mode baca, sama untuk semua judul
  bool newestFirst = false; // urutan daftar episode/chapter

  Future<void> _load() async {
    final s = _sp = await SharedPreferences.getInstance();
    bg = s.getInt('reader:bg') ?? bg;
    tap = s.getInt('reader:tap') ?? tap;
    orient = s.getInt('reader:orient') ?? orient;
    side = s.getInt('reader:side') ?? side;
    dim = s.getDouble('reader:dim') ?? dim;
    fitWidth = s.getBool('reader:fitWidth') ?? fitWidth;
    invertTap = s.getBool('reader:invertTap') ?? invertTap;
    fullscreen = s.getBool('reader:fullscreen') ?? fullscreen;
    showPage = s.getBool('reader:showPage') ?? showPage;
    gray = s.getBool('reader:gray') ?? gray;
    invert = s.getBool('reader:invert') ?? invert;
    crop = s.getBool('reader:crop') ?? crop;
    mode = s.getString('reader:mode') ?? mode;
    newestFirst = s.getBool('list:newest') ?? newestFirst;
    notifyListeners();
  }

  /// Ubah nilai lalu simpan semuanya.
  void update(void Function() change) {
    change();
    final s = _sp;
    if (s != null) {
      s.setInt('reader:bg', bg);
      s.setInt('reader:tap', tap);
      s.setInt('reader:orient', orient);
      s.setInt('reader:side', side);
      s.setDouble('reader:dim', dim);
      s.setBool('reader:fitWidth', fitWidth);
      s.setBool('reader:invertTap', invertTap);
      s.setBool('reader:fullscreen', fullscreen);
      s.setBool('reader:showPage', showPage);
      s.setBool('reader:gray', gray);
      s.setBool('reader:invert', invert);
      s.setBool('reader:crop', crop);
      s.setString('reader:mode', mode);
      s.setBool('list:newest', newestFirst);
    }
    notifyListeners();
  }
}
