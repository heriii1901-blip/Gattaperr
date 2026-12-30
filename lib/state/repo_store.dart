import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Satu ekstensi dari indeks repo (hanya info, APK-nya tidak dijalankan).
class Ext {
  final String pkg, name, lang, version, icon, site;
  final bool nsfw;
  const Ext(this.pkg, this.name, this.lang, this.version, this.icon, this.site,
      [this.nsfw = false]);

  Map<String, dynamic> toJson() => {
    'p': pkg, 'n': name, 'l': lang, 'v': version, 'i': icon, 's': site,
  };
  factory Ext.fromJson(Map j) => Ext(
      '${j['p']}', '${j['n']}', '${j['l']}', '${j['v']}', '${j['i']}', '${j['s']}');
}

List<Ext> _parse(String body) {
  final root = jsonDecode(body);
  final list = root['extensionList']['extensions'] as List;
  return [
    for (final e in list)
      () {
        final sources = (e['sources'] as List?) ?? const [];
        final langs = {for (final s in sources) '${s['language']}'};
        final lang = langs.contains('id')
            ? 'id'
            : langs.length == 1
                ? langs.first
                : 'all';
        return Ext(
          '${e['packageName']}',
          '${e['name']}',
          lang,
          '${e['versionName']}',
          '${e['resources']?['iconUrl'] ?? ''}',
          sources.isEmpty ? '' : '${sources.first['homeUrl'] ?? ''}',
          e['contentWarning'] == 'CONTENT_WARNING_NSFW',
        );
      }(),
  ];
}

class RepoStore extends ChangeNotifier {
  RepoStore._() {
    _load();
  }
  static final instance = RepoStore._();

  List<String> repos = [];
  List<Ext> installed = [];
  bool repoMode = false;
  final Map<String, Future<List<Ext>>> _cache = {};

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    repos = p.getStringList('gattaper:repos') ?? [];
    repoMode = p.getBool('gattaper:repoMode') ?? false;
    installed = [
      for (final s in p.getStringList('gattaper:ext') ?? const <String>[])
        Ext.fromJson(jsonDecode(s) as Map),
    ];
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setStringList('gattaper:repos', repos);
    await p.setBool('gattaper:repoMode', repoMode);
    await p.setStringList(
        'gattaper:ext', [for (final e in installed) jsonEncode(e.toJson())]);
  }

  Future<List<Ext>> fetch(String url) => _cache[url] ??= () async {
    try {
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      return await compute(_parse, utf8.decode(res.bodyBytes));
    } catch (_) {
      _cache.remove(url);
      rethrow;
    }
  }();

  /// Gagal (URL salah / format lain) = lempar error, repo tidak disimpan.
  Future<void> addRepo(String url) async {
    if (repos.contains(url)) return;
    await fetch(url);
    repos = [...repos, url];
    await _save();
  }

  void removeRepo(String url) {
    repos = [...repos]..remove(url);
    _cache.remove(url);
    _save();
  }

  void setMode(bool v) {
    repoMode = v;
    _save();
  }

  bool has(String pkg) => installed.any((e) => e.pkg == pkg);

  void toggle(Ext e) {
    installed = has(e.pkg)
        ? installed.where((x) => x.pkg != e.pkg).toList()
        : [...installed, e];
    _save();
  }
}
