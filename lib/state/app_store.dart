import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/media_models.dart';
import '../data/models.dart';
import '../services/sources/anilist.dart';

/// Data utama app: isi Koleksi/Riwayat, tema, dan state kecil yang dipakai bareng antar halaman.
/// Tersimpan di perangkat (shared_preferences), jadi nggak hilang pas app ditutup.
class AppStore extends ChangeNotifier {
  AppStore._(this._sp);

  static const _kData = 'gattaper:data';
  static const _kTheme = 'gattaper:theme';
  static const _kUpdates = 'gattaper:updates';

  final SharedPreferences _sp;

  List<CollectionItem> items = [];
  List<UpdateEntry> updates = []; // isi menu Terbaru, yang paling baru di atas
  bool refreshing = false; // lagi ngecek episode baru
  ThemeMode themeMode = ThemeMode.system;
  String cat = 'anime'; // tab aktif di Koleksi
  int? viewAid; // anime yang lagi dibuka detailnya dari Koleksi
  int? cariAid; // anime yang lagi dibuka detailnya dari Cari

  static Future<AppStore> load() async {
    final sp = await SharedPreferences.getInstance();
    final s = AppStore._(sp);
    final raw = sp.getString(_kData);
    if (raw != null) {
      try {
        s.items = (jsonDecode(raw) as List)
            .map(
              (e) =>
                  CollectionItem.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
      } catch (_) {
        // data rusak -> mulai kosong
      }
    }
    final rawUp = sp.getString(_kUpdates);
    if (rawUp != null) {
      try {
        s.updates = (jsonDecode(rawUp) as List)
            .map(
              (e) => UpdateEntry.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
      } catch (_) {
        // data rusak -> mulai kosong
      }
    }
    switch (sp.getString(_kTheme)) {
      case 'light':
        s.themeMode = ThemeMode.light;
      case 'dark':
        s.themeMode = ThemeMode.dark;
      default:
        s.themeMode = ThemeMode.system;
    }
    return s;
  }

  void _persist() {
    _sp.setString(_kData, jsonEncode(items.map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  void _persistUpdates() {
    _sp.setString(
      _kUpdates,
      jsonEncode(updates.map((e) => e.toJson()).toList()),
    );
  }

  /// Jumlah episode yang sudah tayang (dari AniList). Null kalau datanya nggak ada.
  static int? airedEps(AnimeDetailData d) =>
      d.nextEp != null ? d.nextEp!.episode - 1 : d.episodes;

  /// Cek semua anime di Koleksi: kalau ada episode baru, masuk ke menu Terbaru.
  /// Balikannya jumlah episode baru yang ketemu. Manga/Hwa/Hua nyusul kalau sumbernya sudah ada.
  Future<int> refreshLibrary() async {
    if (refreshing) return 0;
    refreshing = true;
    notifyListeners();
    final eps = <int, int>{}; // id item -> jumlah episode terbaru
    final fresh = <UpdateEntry>[];
    try {
      final targets = items.where((x) => x.t == 'anime' && x.aid != null);
      for (final x in targets.toList()) {
        try {
          final d = await anilistDetail(x.aid!); // sengaja nggak lewat cache
          final aired = airedEps(d);
          if (aired == null) continue;
          final old = x.eps;
          if (old == null || aired > old) eps[x.id] = aired;
          if (old != null && aired > old) {
            final now = DateTime.now().millisecondsSinceEpoch;
            final from = aired - old > 3 ? aired - 2 : old + 1; // maksimal 3 baris per anime
            for (var e = from; e <= aired; e++) {
              fresh.add(
                UpdateEntry(
                  aid: x.aid!,
                  title: x.n,
                  cover: x.cover,
                  ep: e,
                  ts: now,
                ),
              );
            }
          }
        } catch (_) {
          // satu anime gagal dicek -> lanjut yang lain
        }
      }
      if (eps.isNotEmpty) {
        items = items
            .map((x) => eps.containsKey(x.id) ? x.copyWith(eps: eps[x.id]) : x)
            .toList();
      }
      if (fresh.isNotEmpty) {
        updates = [...fresh.reversed, ...updates].take(100).toList();
        _persistUpdates();
      }
      if (eps.isNotEmpty) _persist();
    } finally {
      refreshing = false;
      notifyListeners();
    }
    return fresh.length;
  }

  /// Hapus dari Riwayat doang (item di Koleksi tetap ada).
  void removeHist(List<int> ids) {
    items = items
        .map((x) => ids.contains(x.id) ? x.copyWith(hid: true) : x)
        .toList();
    _persist();
  }

  bool isFav(int aid) => items.any((x) => x.aid == aid);

  /// Favorit dari halaman detail anime: sekali tekan masuk Koleksi, tekan lagi keluar.
  void toggleFav(AnimeDetailData a) {
    if (isFav(a.aid)) {
      items = items.where((x) => x.aid != a.aid).toList();
    } else {
      final now = DateTime.now().millisecondsSinceEpoch;
      items = [
        CollectionItem(
          id: now,
          aid: a.aid,
          t: 'anime',
          n: a.title,
          cover: a.cover,
          seasons: const [1],
          ts: now,
          eps: airedEps(a),
        ),
        ...items,
      ];
    }
    _persist();
  }

  void setCat(String c) {
    if (c == cat) return;
    cat = c;
    notifyListeners();
  }

  void setView(int? aid) {
    if (aid == viewAid) return;
    viewAid = aid;
    notifyListeners();
  }

  void setCariView(int? aid) {
    if (aid == cariAid) return;
    cariAid = aid;
    notifyListeners();
  }

  void toggleTheme(bool darkNow) {
    themeMode = darkNow ? ThemeMode.light : ThemeMode.dark;
    _sp.setString(_kTheme, darkNow ? 'light' : 'dark');
    notifyListeners();
  }
}
