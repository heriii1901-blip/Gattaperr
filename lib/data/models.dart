import 'package:material_ui/material_ui.dart';

const String kNameKoleksi = 'Koleksi';
const int kMinChars = 2; // minimal huruf sebelum pencarian jalan

/// Kategori media: anime, video, foto.
class Cat {
  final String key;
  final String label;
  final IconData icon;
  const Cat(this.key, this.label, this.icon);
}

const List<Cat> kCats = [
  Cat('anime', 'Anime', Icons.movie_filter_rounded),
  Cat('manga', 'Manga', Icons.menu_book_rounded),
  Cat('video', 'Video', Icons.play_circle_rounded),
  Cat('foto', 'Foto', Icons.photo_library_rounded),
];

Cat catOf(String key) =>
    kCats.firstWhere((c) => c.key == key, orElse: () => kCats.first);

/// Satu item di Koleksi / Riwayat.
/// t = kategori, n = judul, seasons = daftar season (anime),
/// aid = id AniList (anime dari Cari), h = tinggi tile video, c = jumlah lembar foto,
/// ts = waktu (ms), hid = disembunyikan dari Riwayat (tetap ada di Koleksi).
class CollectionItem {
  final int id;
  final String t;
  final String n;
  final List<int> seasons;
  final int? aid;
  final String? mid; // id MangaDex, cuma buat manga
  final String? cover;
  final double h;
  final int c;
  final int ts;
  final bool hid;
  final int? eps; // episode yang sudah tayang saat terakhir dicek (buat deteksi episode baru)
  final List<String> genres; // buat pencarian genre di Koleksi
  
  const CollectionItem({
    required this.id,
    required this.t,
    required this.n,
    this.seasons = const [],
    this.aid,
    this.mid,
    this.cover,
    this.h = 1.3,
    this.c = 1,
    required this.ts,
    this.hid = false,
    this.eps,
    this.genres = const [],
  });

  CollectionItem copyWith({
    List<int>? seasons,
    int? ts,
    bool? hid,
    int? eps,
    List<String>? genres,
  }) =>
      CollectionItem(
        id: id,
        t: t,
        n: n,
        seasons: seasons ?? this.seasons,
        aid: aid,
        mid: mid,
        cover: cover,
        h: h,
        c: c,
        ts: ts ?? this.ts,
        hid: hid ?? this.hid,
        eps: eps ?? this.eps,
        genres: genres ?? this.genres,
      );
  Map<String, dynamic> toJson() => {
    'id': id,
    't': t,
    'n': n,
    'seasons': seasons,
    'aid': aid,
    'mid': mid,
    'cover': cover,
    'h': h,
    'c': c,
    'ts': ts,
    'hid': hid,
    'eps': eps,
    'genres': genres,
  };

  factory CollectionItem.fromJson(Map<String, dynamic> j) => CollectionItem(
    id: (j['id'] as num).toInt(),
    t: j['t'] as String,
    n: j['n'] as String,
    seasons: ((j['seasons'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toList(),
    aid: (j['aid'] as num?)?.toInt(),
    mid: j['mid'] as String?,
    cover: j['cover'] as String?,
    h: ((j['h'] as num?) ?? 1.3).toDouble(),
    c: ((j['c'] as num?) ?? 1).toInt(),
    ts: (j['ts'] as num).toInt(),
    hid: j['hid'] == true,
    eps: (j['eps'] as num?)?.toInt(),
    genres: ((j['genres'] as List?) ?? const []).map((e) => '$e').toList(),
  );
}

/// Satu baris di menu Terbaru: episode baru dari anime di Koleksi.
class UpdateEntry {
  final int aid; // 0 kalau dari manga
  final String? mid; // id manga, cuma buat manga
  final String? ch; // label chapter baru, cuma buat manga
  String get label => mid != null ? (ch ?? 'Chapter baru') : 'Episode $ep';
  final String title;
  final String? cover;
  final int ep;
  final int ts;

  const UpdateEntry({
    this.aid = 0,
    this.mid,
    this.ch,
    required this.title,
    this.cover,
    required this.ep,
    required this.ts,
  });

  Map<String, dynamic> toJson() => {
    'aid': aid,
    'mid': mid,
    'ch': ch,
    'title': title,
    'cover': cover,
    'ep': ep,
    'ts': ts,
  };

  factory UpdateEntry.fromJson(Map<String, dynamic> j) => UpdateEntry(
    aid: (j['aid'] as num?)?.toInt() ?? 0,
    mid: j['mid'] as String?,
    ch: j['ch'] as String?,
    title: j['title'] as String,
    cover: j['cover'] as String?,
    ep: (j['ep'] as num).toInt(),
    ts: (j['ts'] as num).toInt(),
  );
}

/// Warna cover sementara dari nama (sama dengan versi web).
LinearGradient coverGradient(String n) {
  var h = 0;
  for (final r in n.runes) {
    h = (h * 31 + r) % 360;
  }
  Color hsl(double hue, double s, double l) =>
      HSLColor.fromAHSL(1, hue % 360, s, l).toColor();
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [hsl(h.toDouble(), .55, .45), hsl(h + 50.0, .6, .28)],
  );
}

/// "3 menit lalu", "kemarin", dst.
String ago(int ts) {
  final m = ((DateTime.now().millisecondsSinceEpoch - ts) / 60000).floor();
  if (m < 1) return 'baru saja';
  if (m < 60) return '$m menit lalu';
  final h = m ~/ 60;
  if (h < 24) return '$h jam lalu';
  final d = h ~/ 24;
  if (d == 1) return 'kemarin';
  if (d < 7) return '$d hari lalu';
  return '${d ~/ 7} minggu lalu';
}
