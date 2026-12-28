import 'dart:convert';

import 'package:html/parser.dart' as html_parser;

import '../../../data/manga_models.dart';
import '../../../data/media_models.dart';
import 'site.dart';

final Map<String, Map> _voraSeries =
    {}; // detail terakhir per judul, biar chapter nggak minta dua kali

/// VoraToon: situs Next.js. Datanya dibaca dari aliran RSC (header "RSC: 1"),
/// diport dari util extractNextJs milik Keiyoushi.
/// Catatan: ekstensi aslinya punya cadangan lewat WebView kalau gambar chapter
/// belum keluar; di sini belum ada (muncul pesan error kalau kena verifikasi).
class VoraToon extends MangaSite {
  const VoraToon();

  @override
  String get key => 'voratoon';
  @override
  String get name => 'VoraToon';
  @override
  String get defaultBase => 'https://voratoon.co';

  Future<_Rsc> _fetch(String url) async {
    final res = await httpGet(url, headers: {'RSC': '1', 'Referer': '$base/'});
    final body = decode(res);
    if (body.trimLeft().startsWith('<')) {
      // dapat HTML biasa: gabung potongan self.__next_f.push dari script
      final doc = html_parser.parse(body);
      final buf = StringBuffer();
      final re = RegExp(
        r'self\.__next_f\.push\(\s*(\[.*\])\s*\)\s*;?\s*$',
        dotAll: true,
      );
      for (final s in doc.querySelectorAll('script')) {
        final t = s.text;
        if (!t.contains('self.__next_f.push')) continue;
        final raw = re.firstMatch(t)?.group(1);
        if (raw == null) continue;
        try {
          final push = jsonDecode(raw) as List;
          if (push.length > 1 && push[0] == 1 && push[1] is String) {
            buf.write(push[1]);
          }
        } catch (_) {}
      }
      return _Rsc(buf.toString());
    }
    return _Rsc(body);
  }

  SearchItem _card(Map s) {
    final d = (s['data'] as Map?) ?? const {};
    final slug = '${d['slug'] ?? s['id']}';
    return card(slug, '${d['title'] ?? slug}', '${d['coverImage'] ?? ''}');
  }

  @override
  Future<List<SearchItem>> browse({
    String q = '',
    String sort = 'popular',
    List<String> genres = const [],
  }) async {
    final map = genres.isEmpty ? const <String, String>{} : await genreMap();
    final picked = [
      for (final g in genres)
        if (map[g] != null) map[g]!,
    ];
    final qs = StringBuffer('page=1');
    if (q.trim().isNotEmpty) {
      qs.write('&q=${Uri.encodeQueryComponent(q.trim())}');
    } else {
      qs.write('&sort=${sort == 'latest' ? 'new' : 'popular'}');
    }
    if (picked.isNotEmpty) {
      qs.write('&genre=${Uri.encodeQueryComponent(picked.join(','))}');
    }
    final dto = (await _fetch('$base/browse?$qs'))
        .find((m) => m.containsKey('series') && m.containsKey('seriesMeta'));
    if (dto == null) return [];
    return [
      for (final s in (dto['series'] as List? ?? const []))
        if (s is Map) _card(s),
    ];
  }

  @override
  Future<Map<String, String>> genreMap() async {
    final dto = (await _fetch('$base/browse'))
        .find((m) => m.containsKey('genres'));
    return {
      for (final g in (dto?['genres'] as List? ?? const []))
        if (g is Map && g['data'] is Map)
          '${(g['data'] as Map)['name']}': '${(g['data'] as Map)['name']}'
              .toLowerCase(),
    };
  }

  Future<Map> _series(String raw) async {
    final dto = (await _fetch('$base/series/$raw'))
        .find((m) => m.containsKey('series') && m.containsKey('chapters'));
    if (dto == null) throw Exception('Data VoraToon tidak ketemu');
    return _voraSeries[raw] = dto;
  }

  @override
  Future<Manga> detail(String raw) async {
    final dto = await _series(raw);
    final s = (dto['series'] as List?)?.firstOrNull;
    if (s is! Map) throw Exception('Judul tidak ketemu');
    final d = (s['data'] as Map?) ?? const {};
    return Manga(
      id: gid(raw),
      title: '${d['title'] ?? raw}',
      cover: '${d['coverImage'] ?? ''}',
      status: statusId('${d['status'] ?? ''}'),
      description: '${d['synopsis'] ?? ''}'.trim(),
      author: d['author'] is String ? (d['author'] as String).trim() : '',
      genres: [
        for (final g in (d['genres'] as List? ?? const []))
          if (g is Map && g['data'] is Map) '${(g['data'] as Map)['name']}',
      ],
    );
  }

  @override
  Future<List<MangaChapter>> chapters(String raw) async {
    final dto = _voraSeries.remove(raw) ?? await _series(raw);
    _voraSeries.remove(raw);
    final out = <MangaChapter>[];
    for (final c in (dto['chapters'] as List? ?? const [])) {
      if (c is! Map) continue;
      final d = (c['data'] as Map?) ?? const {};
      final idx = (d['index'] ?? c['chapterIndex']) as num?;
      final n = idx == null
          ? ''
          : (idx == idx.truncate() ? '${idx.toInt()}' : '$idx');
      out.add(
        MangaChapter(
          id: gid('$raw/$n'),
          title: '${d['title'] ?? ''}'.trim(),
          number: n,
          lang: 'id',
          at: DateTime.tryParse('${c['createdAt'] ?? c['updatedAt'] ?? ''}'),
        ),
      );
    }
    return oldToNew(out);
  }

  @override
  Future<List<String>> pages(String rawChapter) async {
    final i = rawChapter.indexOf('/');
    final slug = rawChapter.substring(0, i);
    final idx = rawChapter.substring(i + 1);
    final dto = (await _fetch('$base/series/$slug/chapter/$idx'))
        .find((m) => m.containsKey('chapter'));
    final ch = dto?['chapter'];
    final d = ch is Map ? ch['data'] : null;
    final imgs = d is Map ? d['images'] : null;
    final out = [
      if (imgs is List)
        for (final u in imgs)
          if ('$u'.startsWith('http')) '$u',
    ];
    if (out.isEmpty) {
      throw Exception(
        'Gambar chapter belum keluar (mungkin butuh verifikasi di browser)',
      );
    }
    return out;
  }

  @override
  String webUrl(String raw) => '$base/series/$raw';
}

/// Pembaca aliran React Server Components ("<id>:<json>" per baris).
class _Rsc {
  final Map<String, String> _chunks = {};
  final Map<String, dynamic> _models = {};
  final List<dynamic> _rows = [];

  _Rsc(String body) {
    var pos = 0;
    final hex = RegExp(r'^[0-9a-fA-F]+$');
    while (pos < body.length) {
      final colon = body.indexOf(':', pos);
      if (colon == -1) break;
      final id = body.substring(pos, colon);
      if (id.isEmpty || !hex.hasMatch(id)) {
        pos++;
        continue;
      }
      pos = colon + 1;
      if (pos >= body.length) break;
      if (body[pos] == 'T') {
        // potongan teks: T<panjangBytesHex>,<isi>
        pos++;
        final comma = body.indexOf(',', pos);
        if (comma == -1) break;
        final byteLen = int.tryParse(body.substring(pos, comma), radix: 16);
        if (byteLen == null) break;
        pos = comma + 1;
        final start = pos;
        var bytes = 0;
        while (pos < body.length && bytes < byteLen) {
          final c = body.codeUnitAt(pos);
          if (c < 0x80) {
            bytes += 1;
          } else if (c < 0x800) {
            bytes += 2;
          } else if (c >= 0xD800 && c <= 0xDBFF) {
            bytes += 4;
            pos++;
          } else {
            bytes += 3;
          }
          pos++;
        }
        final end = pos > body.length ? body.length : pos;
        final content = body.substring(start, end);
        _chunks[id] = content;
        try {
          _rows.add(jsonDecode(content));
        } catch (_) {}
      } else {
        final r = _parseAt(body, pos);
        if (r.$1 != null) {
          _rows.add(r.$1);
          _models[id] = r.$1;
        }
        pos = r.$2;
      }
    }
  }

  (dynamic, int) _parseAt(String body, int start) {
    if (start >= body.length) return (null, start);
    var depth = 0;
    var inStr = false;
    var esc = false;
    var i = start;
    while (i < body.length) {
      final c = body[i++];
      if (esc) {
        esc = false;
        continue;
      }
      if (c == r'\' && inStr) {
        esc = true;
        continue;
      }
      if (c == '"') {
        inStr = !inStr;
        continue;
      }
      if (inStr) continue;
      if (c == '{' || c == '[') {
        depth++;
      } else if (c == '}' || c == ']') {
        if (--depth == 0) {
          try {
            return (jsonDecode(body.substring(start, i)), i);
          } catch (_) {
            return (null, i);
          }
        }
      }
      if (depth == 0 && (c == ' ' || c == '\n' || c == '\r' || c == '\t')) {
        try {
          return (jsonDecode(body.substring(start, i - 1)), i);
        } catch (_) {
          return (null, i);
        }
      }
    }
    return (null, i);
  }

  // ---- ganti referensi "$..." jadi nilainya ----
  dynamic _resolve(dynamic v, Set<String> resolving) {
    if (v is Map) {
      return {for (final e in v.entries) e.key: _resolve(e.value, resolving)};
    }
    if (v is List) return [for (final e in v) _resolve(e, resolving)];
    if (v is String && v.startsWith(r'$') && v.length >= 2) {
      if (v == r'$undefined') return null;
      if (v == r'$Infinity' ||
          v == r'$-Infinity' ||
          v == r'$NaN' ||
          v == r'$-0') {
        return v.substring(1);
      }
      final k = v[1];
      if (k == r'$') return v.substring(1);
      if (k == 'D' || k == 'n') return v.substring(2);
      if (k == 'Q') return _mapRef(v.substring(2), resolving) ?? v;
      if (k == 'W') return _setRef(v.substring(2), resolving) ?? v;
      if (k == 'L' || k == '@')
        return _modelRef(v.substring(2), resolving) ?? v;
      return _modelRef(v.substring(1), resolving) ?? v;
    }
    return v;
  }

  dynamic _walk(dynamic v, String seg) {
    if (v is Map) return v[seg];
    if (v is List) {
      if (v.length >= 4 && v[0] == r'$') {
        if (seg == 'type') return v[1];
        if (seg == 'key') return v[2];
        if (seg == 'props') return v[3];
      }
      final i = int.tryParse(seg);
      return (i != null && i >= 0 && i < v.length) ? v[i] : null;
    }
    return null;
  }

  dynamic _modelRef(String ref, Set<String> resolving) {
    final seg = ref.split(':');
    final id = seg[0];
    if (seg.length == 1 && _chunks.containsKey(id)) return _chunks[id];
    if (resolving.contains(id) || !_models.containsKey(id)) return null;
    final guard = {...resolving, id};
    dynamic value = _models[id];
    for (var i = 1; i < seg.length; i++) {
      if (value is String && value.startsWith(r'$')) {
        value = _resolve(value, guard);
      }
      value = _walk(value, seg[i]);
      if (value == null) return null;
    }
    return _resolve(value, guard);
  }

  dynamic _mapRef(String id, Set<String> resolving) {
    if (resolving.contains(id)) return null;
    final entries = _models[id];
    if (entries is! List) return null;
    final resolved = _resolve(entries, {...resolving, id}) as List;
    return {
      for (final p in resolved)
        if (p is List && p.length == 2) '${p[0]}': p[1],
    };
  }

  dynamic _setRef(String id, Set<String> resolving) {
    if (resolving.contains(id)) return null;
    final values = _models[id];
    if (values is! List) return null;
    return _resolve(values, {...resolving, id});
  }

  dynamic _dfs(dynamic v, bool Function(Map) p) {
    if (v is Map) {
      if (p(v)) return v;
      for (final c in v.values) {
        final r = _dfs(c, p);
        if (r != null) return r;
      }
    } else if (v is List) {
      for (final c in v) {
        final r = _dfs(c, p);
        if (r != null) return r;
      }
    }
    return null;
  }

  /// Objek pertama di aliran yang memenuhi syarat [p].
  Map? find(bool Function(Map) p) {
    for (final row in _rows) {
      final r = _dfs(_resolve(row, {}), p);
      if (r is Map) return r;
    }
    return null;
  }
}
