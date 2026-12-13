import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/media_models.dart';
import '../data/models.dart';

/// Data utama app: isi Koleksi/Riwayat, tema, dan state kecil yang dipakai bareng antar halaman.
/// Tersimpan di perangkat (shared_preferences), jadi nggak hilang pas app ditutup.
class AppStore extends ChangeNotifier {
  AppStore._(this._sp);

  static const _kData = 'gattaper:data';
  static const _kTheme = 'gattaper:theme';

  final SharedPreferences _sp;
  final math.Random _rnd = math.Random();

  List<CollectionItem> items = [];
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

  /// Tombol + : tambah ke Koleksi. Season baru anime yang sama menyatu ke wadah yang sama.
  void save(String t, String n, int s) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (t == 'anime') {
      final i = items.indexWhere(
        (x) => x.t == 'anime' && x.n.toLowerCase() == n.toLowerCase(),
      );
      if (i >= 0) {
        final ex = items[i];
        final next = [...items];
        next[i] = ex.copyWith(
          seasons: ex.seasons.contains(s) ? ex.seasons : [...ex.seasons, s],
          ts: now,
          hid: false,
        );
        items = next;
      } else {
        items = [
          CollectionItem(id: now, t: t, n: n, seasons: [s], ts: now),
          ...items,
        ];
      }
    } else {
      items = [
        CollectionItem(
          id: now,
          t: t,
          n: n,
          h: 1 + _rnd.nextDouble() * 0.9,
          c: 3 + _rnd.nextInt(8),
          ts: now,
        ),
        ...items,
      ];
    }
    _persist();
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
