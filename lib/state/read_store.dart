import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/manga_models.dart';

/// Catatan baca satu judul manga: chapter terakhir, halaman terakhir, chapter yang sudah dibaca, mode baca.
class MangaRead {
  final String mid;
  String title;
  String cover;
  String lastId = '';
  String lastLabel = '';
  int page = 0;
  int at = 0; // kapan terakhir dibaca (0 = nggak masuk riwayat)
  String mode = 'webtoon'; // webtoon | ltr | rtl
  final Set<String> read = {};
  final Map<String, int> pages = {}; // halaman terakhir per chapter (mulai dari 0)

  MangaRead(this.mid, {this.title = '', this.cover = ''});

  Map<String, dynamic> toJson() => {
    'title': title,
    'cover': cover,
    'lastId': lastId,
    'lastLabel': lastLabel,
    'page': page,
    'at': at,
    'mode': mode,
    'read': read.toList(),
    'pages': pages,
  };

  factory MangaRead.fromJson(String mid, Map<String, dynamic> j) =>
      MangaRead(mid, title: '${j['title'] ?? ''}', cover: '${j['cover'] ?? ''}')
        ..lastId = '${j['lastId'] ?? ''}'
        ..lastLabel = '${j['lastLabel'] ?? ''}'
        ..page = (j['page'] as num?)?.toInt() ?? 0
        ..at = (j['at'] as num?)?.toInt() ?? 0
        ..mode = '${j['mode'] ?? 'webtoon'}'
        ..read.addAll(((j['read'] as List?) ?? const []).map((e) => '$e'))
        ..pages.addAll({
          for (final e in ((j['pages'] as Map?) ?? const {}).entries)
            '${e.key}': (e.value as num).toInt(),
        });
}

/// Riwayat dan progres baca manga, disimpan di perangkat.
class ReadStore extends ChangeNotifier {
  ReadStore._() {
    _load();
  }
  static final ReadStore instance = ReadStore._();
  static const _key = 'gattaper:read';

  final Map<String, MangaRead> _data = {};
  SharedPreferences? _sp;

  Future<void> _load() async {
    _sp = await SharedPreferences.getInstance();
    try {
      _fill(jsonDecode(_sp!.getString(_key) ?? '{}') as Map<String, dynamic>);
    } catch (_) {
      // data rusak -> mulai kosong
    }
    notifyListeners();
  }

  void _fill(Map<String, dynamic> m) {
    m.forEach((k, v) {
      _data[k] = MangaRead.fromJson(k, Map<String, dynamic>.from(v as Map));
    });
  }

  /// Isi backup: semua progres baca manga.
  Map<String, dynamic> toBackup() =>
      jsonDecode(jsonEncode(_data)) as Map<String, dynamic>;

  Future<void> restoreBackup(Object? m) async {
    _sp ??= await SharedPreferences.getInstance();
    _data.clear();
    if (m is Map) {
      try {
        _fill(Map<String, dynamic>.from(m));
      } catch (_) {
        // sebagian data rusak -> dilewati
      }
    }
    _persist();
  }

  MangaRead? of(String mid) => _data[mid];
  MangaRead _of(String mid) => _data.putIfAbsent(mid, () => MangaRead(mid));

  bool isRead(String mid, String chapterId) =>
      _data[mid]?.read.contains(chapterId) ?? false;

  String modeOf(String mid) => _data[mid]?.mode ?? 'webtoon';

  /// Halaman terakhir (mulai dari 0) di chapter ini.
  /// null kalau belum pernah dibuka atau sudah dibaca sampai habis.
  int? pageOf(String mid, String chapterId) {
    final s = _data[mid];
    if (s == null || s.read.contains(chapterId)) return null;
    final p = s.pages[chapterId];
    if (p != null) return p;
    return s.lastId == chapterId ? s.page : null;
  }

  /// Halaman untuk melanjutkan chapter ini saat dibuka lagi.
  int resumePage(String mid, String chapterId) {
    final s = _data[mid];
    if (s == null) return 0;
    return s.pages[chapterId] ?? (s.lastId == chapterId ? s.page : 0);
  }

  /// Satu baris per judul, yang paling baru dibaca di atas.
  List<MangaRead> get history {
    final l = _data.values.where((m) => m.at > 0).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    return l;
  }

  void setMode(String mid, String mode) {
    _of(mid).mode = mode;
    _persist();
  }

  /// Dipanggil tiap chapter dibuka: masuk riwayat, halaman balik ke awal kalau chapter-nya beda.
  void open(Manga m, MangaChapter c) {
    final s = _of(m.id)
      ..title = m.title
      ..cover = m.cover
      ..lastLabel = c.short
      ..at = DateTime.now().millisecondsSinceEpoch;
    if (s.lastId != c.id) s.page = s.pages[c.id] ?? 0;
    s.lastId = c.id;
    if (!s.read.contains(c.id)) s.pages.putIfAbsent(c.id, () => s.page);
    _persist();
  }

  /// Simpan halaman terakhir (tanpa memicu rebuild, soalnya sering dipanggil).
  void savePage(String mid, int page) {
    final s = _of(mid)
      ..page = page
      ..at = DateTime.now().millisecondsSinceEpoch;
    if (s.lastId.isNotEmpty) s.pages[s.lastId] = page;
    _persist(notify: false);
  }

  void markRead(String mid, String chapterId) {
    if (!_of(mid).read.add(chapterId)) return;
    _persist();
  }

  void toggleRead(String mid, String chapterId) {
    final s = _of(mid);
    if (!s.read.add(chapterId)) s.read.remove(chapterId);
    _persist();
  }

  /// Hapus dari Riwayat doang (judul di Koleksi tetap ada).
  void removeHistory(String mid) {
    _of(mid).at = 0;
    _persist();
  }

  void _persist({bool notify = true}) {
    _sp?.setString(_key, jsonEncode(_data));
    if (notify) notifyListeners();
  }
}
