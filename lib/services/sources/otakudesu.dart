import '../../data/media_models.dart';
import '../cache.dart';
import '../disk_cache.dart';
import 'anilist.dart';
import 'anime_indo_scraper.dart';
import 'animasu_scraper.dart';
import 'otakudesu_scraper.dart';

class OtakuStream {
  final String title;
  final String streamUrl;
  final Map<String, dynamic> download;

  /// Alamat situs asal, dikirim sebagai Referer supaya host video tidak kasih 403
  final String referer;
  final List<Map<String, String>> mirrors;
  const OtakuStream(
    this.title,
    this.streamUrl,
    this.download, [
    this.referer = '',
    this.mirrors = const [],
  ]);
}

/// Satu situs sumber tonton. Urutan di [_sites] = urutan dicoba.
class _Site {
  final String name;
  final String base;
  final Future<List<dynamic>> Function(String q) search;
  final Future<List<Map<String, String>>> Function(String id) episodes;
  final Future<Map<String, dynamic>> Function(String epId) episode;
  const _Site(this.name, this.base, this.search, this.episodes, this.episode);
}

/// Nambah situs cadangan = bikin scraper-nya, lalu tambah satu baris di sini.
final List<_Site> _sites = [
  _Site('Otakudesu', kOtakudesuBase, otakuSearch, otakuEpisodes, otakuEpisode),
  _Site('Animasu', kAnimasuBase, animasuSearch, animasuEpisodes, animasuEpisode),
  _Site('Anime-Indo', kAnimeIndoBase, animeIndoSearch, animeIndoEpisodes,
      animeIndoEpisode),
];

const _noise = {
  'episode',
  'subtitle',
  'indonesia',
  'sub',
  'indo',
  'batch',
  'season',
};

// Nomor season dari judul: "3rd Season", "Season 3", "S3", "Third Season".
// null = judul tidak menyebut season.
int? _season(String s) {
  final t = s.toLowerCase();
  final m = RegExp(r'(\d+)\s*(?:st|nd|rd|th)\s*season').firstMatch(t) ??
      RegExp(r'season\s*(\d+)').firstMatch(t) ??
      RegExp(r'\bs(\d+)\b').firstMatch(t);
  if (m != null) return int.parse(m.group(1)!);
  const w = {'second': 2, 'third': 3, 'fourth': 4, 'fifth': 5, 'sixth': 6};
  for (final e in w.entries) {
    if (RegExp('\\b${e.key}\\s+season').hasMatch(t)) return e.value;
  }
  return null;
}

Set<String> _words(String s) {
  final t = s
      .toLowerCase()
      .replaceAll(RegExp(r'\b\d+\s*(st|nd|rd|th)\s+season\b'), ' ')
      .replaceAll(RegExp(r'\b(second|third|fourth|fifth|sixth)\s+season\b'), ' ')
      .replaceAll(RegExp(r'\bs\d+\b'), ' ')
      .replaceAll('otomege', 'otome game')
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r'ou|oo'), 'o')
      .replaceAll('uu', 'u')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty && !_noise.contains(w) && int.tryParse(w) == null);
  return t.toSet();
}

// Kemiripan judul (Jaccard): makin sedikit kata nyasar, makin tinggi skornya
double _score(String want, String got) {
  final w = _words(want);
  final g = _words(got);
  if (w.isEmpty || g.isEmpty) return 0;
  var s = w.intersection(g).length / w.union(g).length;
  // Season beda = judul lain (Tensura S3 jangan kebuka buat S2 / S4)
  final a = _season(want);
  final b = _season(got);
  if (a != null && b != null && a != b) {
    s *= .3;
  } else if ((a == null) != (b == null) && (a ?? b) != 1) {
    s *= .7; // salah satu menyebut season 2+, yang lain tidak
  }
  return s;
}

// Judul berhuruf Jepang tidak berguna buat dicari di situs Indonesia
final _cjk = RegExp(r'[\u3000-\u9fff\uff00-\uffef]');

// Ejaan AniList yang beda dengan situs (tambah pasangan lain di sini kalau nemu)
String _fix(String s) => s.replaceAllMapped(
      RegExp('otomege', caseSensitive: false),
      (_) => 'Otome Game',
    );

// Beberapa variasi kata kunci dari satu judul, karena pencarian situs itu literal
List<String> _variants(String t) {
  final out = <String>[];
  void add(String s) {
    final v = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (v.length >= 3 && !out.contains(v)) out.add(v);
  }

  final fixed = _fix(t);
  add(fixed);
  add(t);
  if (fixed.contains(':')) add(fixed.split(':').first);
  final w = fixed.split(RegExp(r'\s+'));
  if (w.length > 4) {
    add(w.take(4).join(' ')); // 4 kata pertama
    add(w.skip(1).join(' ')); // tanpa kata pertama
  }
  return out;
}

Future<String> _findAnimeId(AnimeDetailData a, _Site site) async {
  // Romaji dulu, lalu sinonim, judul Inggris paling akhir
  final titles = <String>{
    for (final t in [a.title, ...a.synonyms, a.altTitle])
      if (t.trim().isNotEmpty && !_cjk.hasMatch(t)) t.trim(),
  }.toList();
  final queries = <String>[];
  for (final t in titles) {
    for (final q in _variants(t)) {
      if (!queries.contains(q)) queries.add(q);
    }
  }
  String? bestId;
  var bestTitle = '';
  var best = 0.0;
  var tried = 0;
  var gotAny = false;
  Object? lastErr;
  final qs = queries.take(10).toList();
  // 3 kata kunci dicari barengan per putaran (dulu satu-satu), berhenti begitu ada yang cocok
  for (var i = 0; i < qs.length && best < 0.6; i += 3) {
    final results = await Future.wait([
      for (final q in qs.skip(i).take(3))
        site.search(q).then<List<dynamic>?>((v) => v).catchError((Object e) {
          lastErr = e;
          return null;
        }),
    ]);
    for (final res in results) {
      tried++;
      if (res == null) continue;
      if (res.isNotEmpty) gotAny = true;
      for (final r in res) {
        final got = '${r['title']}';
        for (final t in titles) {
          final s = _score(t, got);
          if (s > best) {
            best = s;
            bestId = '${r['id']}';
            bestTitle = got;
          }
        }
      }
    }
  }
  if (bestId == null && !gotAny && lastErr != null) throw lastErr!;
  if (bestId == null || best < 0.4) {
    throw Exception(
      gotAny
          ? 'Ada hasil tapi judulnya beda jauh (terdekat "$bestTitle", cocok ${(best * 100).round()}%)'
          : 'Pencarian kosong, dicoba $tried kata kunci (contoh: "${queries.isEmpty ? '' : queries.first}")',
    );
  }
  return bestId;
}

// Nomor episode dari judul ("Episode 12") atau dari id ("...-episode-12"),
// atau judul yang isinya angka saja ("12").
int? _epNo(Map<String, String> e) {
  final m = RegExp(r'episode\s*(\d+)', caseSensitive: false)
          .firstMatch(e['title'] ?? '') ??
      RegExp(r'episode-(\d+)', caseSensitive: false).firstMatch(e['id'] ?? '');
  if (m != null) return int.parse(m.group(1)!);
  return int.tryParse((e['title'] ?? '').trim());
}

String? _pickEp(List<Map<String, String>> list, int epNo) {
  for (final e in list) {
    if (_epNo(e) == epNo) return e['id'];
  }
  return null;
}

// Hasil pencocokan judul (anime -> id di situs) disimpan di memori dan di disk,
// jadi cuma sekali nyari seumur app, bukan tiap episode ditekan.
Future<String> _animeIdCached(_Site site, AnimeDetailData a) {
  final key = 'match2:${site.name}:${a.aid}'; // match2 = buang hasil lama yang salah season
  return cached<String>(key, () async {
    final hit = await DiskCache.get(key, const Duration(days: 60));
    if (hit is String && hit.isNotEmpty) return hit;
    final id = await _findAnimeId(a, site);
    await DiskCache.put(key, id);
    return id;
  });
}

// Daftar episode di situs tonton, juga disimpan. fresh = abaikan simpanan, ambil ulang.
Future<List<Map<String, String>>> _episodesCached(
  _Site site,
  String id, {
  bool fresh = false,
}) {
  final key = 'eps2:${site.name}:$id'; // eps2 = sudah ada tanggal
  if (fresh) uncache(key);
  return cached<List<Map<String, String>>>(key, () async {
    if (!fresh) {
      final hit = await DiskCache.get(key, const Duration(days: 7));
      if (hit is List && hit.isNotEmpty) {
        return [for (final e in hit) Map<String, String>.from(e as Map)];
      }
    }
    final l = await site.episodes(id);
    if (l.isNotEmpty) await DiskCache.put(key, l);
    return l;
  });
}

/// Tanggal rilis sub Indo per nomor episode (dd/mm/yyyy), dari Otakudesu.
/// Kosong kalau judulnya tidak ketemu atau situsnya gagal.
Future<Map<int, String>> episodeDates(AnimeDetailData a) async {
  Map<int, String> read(List<Map<String, String>> list) {
    final out = <int, String>{};
    for (final e in list) {
      final no = _epNo(e);
      final date = e['date'] ?? '';
      if (no != null && date.isNotEmpty) out[no] = date;
    }
    return out;
  }

  try {
    final site = _sites.first;
    final id = await _animeIdCached(site, a);
    var out = read(await _episodesCached(site, id));
    // ada episode baru yang belum masuk simpanan: ambil ulang sekali
    final aired = a.nextEp == null ? 0 : a.nextEp!.episode - 1;
    if (aired > 0 && !out.containsKey(aired)) {
      out = read(await _episodesCached(site, id, fresh: true));
    }
    return out;
  } catch (_) {
    return {};
  }
}

/// Dipanggil pas halaman detail kebuka: cocokin judul dan ambil daftar episode di tiap
/// situs di latar belakang, jadi pas episode ditekan tinggal ambil link videonya.
void prefetchStream(AnimeDetailData a) {
  for (final site in _sites) {
    _animeIdCached(site, a)
        .then((id) => _episodesCached(site, id))
        .catchError((Object _) => <Map<String, String>>[]);
  }
}

Future<OtakuStream> _streamFrom(
  _Site site,
  AnimeDetailData a,
  int epNo,
) async {
  final id = await _animeIdCached(site, a);
  var list = await _episodesCached(site, id);
  if (list.isEmpty) {
    throw Exception('Daftar episode kosong di ${site.name}');
  }
  var epId = _pickEp(list, epNo);
  if (epId == null) {
    // daftar simpanan mungkin belum punya episode baru: ambil ulang sekali
    list = await _episodesCached(site, id, fresh: true);
    epId = _pickEp(list, epNo);
  }
  if (epId == null) throw Exception('Episode $epNo belum ada di ${site.name}');
  final ep = await site.episode(epId);
  final link = ep['stream_link'];
  if (link is! String || link.isEmpty) {
    throw Exception('Link tonton episode $epNo kosong di ${site.name}');
  }
  return OtakuStream(
    '${ep['title']}',
    link,
    Map<String, dynamic>.from((ep['download'] as Map?) ?? {}),
    site.base,
    [
      for (final m in (ep['mirrors'] as List? ?? const []))
        {'name': '${site.name} - ${m['name']}', 'url': '${m['url']}'},
      if ((ep['mirrors'] as List? ?? const []).isEmpty)
        {'name': site.name, 'url': link},
    ],
  );
}

String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');

/// Cari anime dari detail AniList, cocokin nomor episode, balikin link tonton.
/// Semua situs dicoba barengan (dulu satu per satu), hasilnya dipakai sesuai urutan
/// prioritas: Otakudesu, lalu Animasu, lalu Anime-Indo. Situs yang lebih prioritas
/// ditunggu maksimal 10 detik sebelum pindah ke yang berikutnya.
Future<OtakuStream> otakudesuStream(AnimeDetailData a, int epNo) async {
  final errors = List<String>.filled(_sites.length, '');
  final runs = <Future<OtakuStream?>>[
    for (final (i, site) in _sites.indexed)
      _streamFrom(site, a, epNo).then<OtakuStream?>((s) => s).catchError((
        Object e,
      ) {
        errors[i] = '${site.name}: ${_msg(e)}';
        return null;
      }),
  ];
  for (var i = 0; i < runs.length; i++) {
    final s = i == runs.length - 1
        ? await runs[i]
        : await runs[i].timeout(
            const Duration(seconds: 10),
            onTimeout: () {
              errors[i] = '${_sites[i].name}: terlalu lama';
              return null;
            },
          );
    if (s != null) {
      // situs lain yang selesai belakangan ikut masuk daftar Server, tanpa menunda video
      for (var j = 0; j < runs.length; j++) {
        if (j == i) continue;
        runs[j].then((o) {
          if (o == null) {
            s.mirrors.add({
              'name': _sites[j].name,
              'url': '',
              'error': errors[j],
            });
            return;
          }
          for (final m in o.mirrors) {
            if (!s.mirrors.any((x) => x['url'] == m['url'])) s.mirrors.add(m);
          }
        });
      }
      return s;
    }
  }
  throw Exception(
    'Episode $epNo tidak ketemu di semua sumber\n${errors.where((e) => e.isNotEmpty).join('\n')}',
  );
}

/// Satu anime di daftar "baru update" Otakudesu.
class OtakuLatest {
  final String title;
  final String thumb;
  final String episode;
  final String day;
  const OtakuLatest({
    required this.title,
    required this.thumb,
    required this.episode,
    required this.day,
  });
}

/// Anime yang lagi tayang dan baru update di Otakudesu (dari scraper /home).
Future<List<OtakuLatest>> otakudesuLatest() async {
  final l = await otakuHome();
  return [
    for (final e in l)
      if (e is Map && '${e['title']}'.trim().isNotEmpty)
        OtakuLatest(
          title: '${e['title']}'.trim(),
          thumb: '${e['thumb'] ?? ''}'.trim(),
          episode: '${e['episode'] ?? ''}'
              .trim()
              .replaceFirst(RegExp('episode', caseSensitive: false), 'Ep'),
          day: '${e['day_updated'] ?? ''}'.trim(),
        ),
  ];
}

/// Cocokin judul Otakudesu ke id AniList (biar bisa dibuka di halaman detail).
Future<int?> otakudesuToAid(String title) async {
  final r = await anilistSearch(title);
  if (r.isEmpty) return null;
  SearchItem? best;
  var bs = -1.0;
  for (final it in r) {
    final s = _score(title, it.title);
    if (s > bs) {
      bs = s;
      best = it;
    }
  }
  return best?.aid;
}
