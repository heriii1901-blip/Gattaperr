import 'dart:async';
import 'dart:convert';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import 'site_prefs.dart';

const kBrowserUA =
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Mobile Safari/537.36';

/// Satu situs manga (scraper ala ekstensi Tachiyomi/Keiyoushi).
///
/// ID yang dipakai app selalu berawalan kunci situs: "komiku:slug-manga".
/// Fungsi di bawah menerima `raw` = ID tanpa awalan itu.
/// Kalau domain situs ganti, ubah `base` di file situs yang bersangkutan.
abstract class MangaSite {
  const MangaSite();

  String get key; // awalan ID, huruf kecil
  String get name; // nama yang tampil
  String get defaultBase; // alamat bawaan situs, tanpa "/" di akhir

  /// Alamat yang dipakai kode lain. Bisa diubah dari Pengaturan → Sumber.
  String get base => SitePrefs.base(key, defaultBase);
  /// Daftar judul. q kosong = daftar populer/terbaru. sort: popular | latest.
  Future<List<SearchItem>> browse({
    String q = '',
    String sort = 'popular',
    List<String> genres = const [],
  });

  /// Genre yang didukung situs: nama tampil -> nilai yang dikirim.
  Future<Map<String, String>> genreMap() async => const {};

  /// Berapa genre sekaligus yang diterima situs (0 = bebas).
  int get maxGenres => 0;

  Future<Manga> detail(String raw);

  /// Semua chapter, urut dari lama ke baru.
  Future<List<MangaChapter>> chapters(String raw);

  /// URL gambar tiap halaman satu chapter (rawChapter = ID chapter tanpa awalan).
  Future<List<String>> pages(String rawChapter);

  String webUrl(String raw);

  /// Header buat ambil gambar halaman dan cover.
  Map<String, String> imageHeaders() => {
    'User-Agent': kBrowserUA,
    'Referer': '$base/',
  };

  String gid(String raw) => '$key:$raw';

  SearchItem card(String raw, String title, String cover) => SearchItem(
    id: gid(raw),
    type: 'manga',
    title: title,
    cover: cover,
    sub: name,
    source: name,
  );
}

// ---------------------------------------------------------------- HTTP

void _check(http.Response res) {
  if (res.statusCode >= 200 && res.statusCode < 300) return;
  final cf = res.statusCode == 403 || res.statusCode == 503;
  throw Exception(
    cf
        ? 'Situs menolak (HTTP ${res.statusCode}), kemungkinan tantangan Cloudflare'
        : 'HTTP ${res.statusCode}',
  );
}

Future<http.Response> httpGet(
  String url, {
  Map<String, String>? headers,
}) async {
  final res = await http
      .get(
        Uri.parse(url),
        headers: {
          'User-Agent': kBrowserUA,
          'Accept-Language': 'id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7',
          ...?headers,
        },
      )
      .timeout(const Duration(seconds: 20));
  _check(res);
  return res;
}

String decode(http.Response r) =>
    utf8.decode(r.bodyBytes, allowMalformed: true);

Future<Document> getDoc(String url, {Map<String, String>? headers}) async =>
    html_parser.parse(decode(await httpGet(url, headers: headers)));

Future<dynamic> getJsonBody(String url, {Map<String, String>? headers}) async =>
    jsonDecode(decode(await httpGet(url, headers: headers)));

// ---------------------------------------------------------------- HTML

String absUrl(String base, String href) =>
    Uri.parse('$base/').resolve(href.trim()).toString();

String txt(Element? e) => e?.text.trim() ?? '';

/// Teks langsung milik elemen (tanpa teks anak-anaknya).
String ownText(Element e) =>
    e.nodes.whereType<Text>().map((t) => t.text).join().trim();

String stripQuery(String url) {
  final i = url.indexOf('?');
  return i < 0 ? url : url.substring(0, i);
}

String unescape(String s) => html_parser.parse(s).documentElement?.text ?? s;

// ---------------------------------------------------------------- chapter

String chapNum(String name) {
  final m =
      RegExp(
        r'(?:chapter|chap|ch\.?|bab|episode|ep\.?)\s*(\d+(?:[.,]\d+)?)',
        caseSensitive: false,
      ).firstMatch(name) ??
      RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(name);
  if (m == null) return '';
  return m.group(1)!.replaceAll(',', '.').replaceFirst(RegExp(r'\.0+$'), '');
}

String chapTitle(String name, String number) {
  if (number.isEmpty) {
    return name.trim().toLowerCase() == 'oneshot' ? '' : name.trim();
  }
  return name
      .replaceFirst(
        RegExp(
          r'^\s*(?:chapter|chap|ch\.?|bab)\s*\d+(?:[.,]\d+)?\s*[-:–.]?\s*',
          caseSensitive: false,
        ),
        '',
      )
      .trim();
}

/// Urutkan dari lama ke baru. Kalau semua punya nomor, urut nomor; kalau tidak,
/// dianggap daftar dari situs itu terbaru-dulu lalu dibalik.
List<MangaChapter> oldToNew(List<MangaChapter> l) {
  final nums = [for (final c in l) double.tryParse(c.number)];
  if (nums.isNotEmpty && nums.every((n) => n != null)) {
    final idx = List<int>.generate(l.length, (i) => i)
      ..sort((a, b) {
        final d = nums[a]!.compareTo(nums[b]!);
        return d != 0 ? d : b.compareTo(a);
      });
    return [for (final i in idx) l[i]];
  }
  return l.reversed.toList();
}

/// "3 jam lalu", "2 hari lalu", "5 mnt" -> waktu perkiraan.
DateTime? relDate(String s) {
  final m = RegExp(r'(\d+)\s*([a-z]+)').firstMatch(s.toLowerCase());
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  final u = m.group(2)!;
  final now = DateTime.now();
  if (u.startsWith('det') || u == 'dtk') {
    return now.subtract(Duration(seconds: n));
  }
  if (u.startsWith('men') || u == 'mnt') {
    return now.subtract(Duration(minutes: n));
  }
  if (u.startsWith('jam')) return now.subtract(Duration(hours: n));
  if (u.startsWith('har')) return now.subtract(Duration(days: n));
  if (u.startsWith('mgg') || u.startsWith('ming')) {
    return now.subtract(Duration(days: n * 7));
  }
  if (u.startsWith('bul') || u == 'bln') {
    return now.subtract(Duration(days: n * 30));
  }
  if (u.startsWith('tah') || u == 'thn') {
    return now.subtract(Duration(days: n * 365));
  }
  return null;
}

/// "20/12/2026" -> tanggal.
DateTime? dmy(String s) {
  final m = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(s);
  if (m == null) return null;
  return DateTime.tryParse(
    '${m.group(3)}-${m.group(2)!.padLeft(2, '0')}-${m.group(1)!.padLeft(2, '0')}',
  );
}

/// Status dari teks situs ke istilah yang dipakai app.
String statusId(String raw) {
  final s = raw.trim().toLowerCase();
  if (s.isEmpty) return '';
  if (s.contains('ongoing') ||
      s.contains('on-going') ||
      s.contains('berjalan')) {
    return 'Berjalan';
  }
  if (s == 'end' || s.contains('complet') || s.contains('tamat'))
    return 'Tamat';
  if (s.contains('hiatus')) return 'Hiatus';
  if (s.contains('cancel')) return 'Dibatalkan';
  return '';
}
