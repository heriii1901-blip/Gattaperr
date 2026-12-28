import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/manga_models.dart';
import '../data/media_models.dart';
import '../data/models.dart';
import '../services/manga_cache.dart';
import '../services/sources/anilist.dart';
import '../services/sources/manga/hub.dart' show mangaChapters;
import 'category_store.dart';
import 'read_store.dart';
import 'watch_store.dart';

/// Data utama app: isi Koleksi/Riwayat, tema, dan state kecil yang dipakai bareng antar halaman.
/// Tersimpan di perangkat (shared_preferences), jadi nggak hilang pas app ditutup.
class AppStore extends ChangeNotifier {
  AppStore._(this._sp);

  static const _kData = 'gattaper:data';
  static const _kTheme = 'gattaper:theme';
  static const _kUpdates = 'gattaper:updates';
  static const _kSeen = 'gattaper:updates_seen';
  static const _kLastCheck = 'gattaper:last_check';
  static const _kGridKoleksi = 'gattaper:grid_koleksi';
   static const _kGridCari = 'gattaper:grid_cari';
  static const _kName = 'gattaper:profile_name';
  static const _kPhoto = 'gattaper:profile_photo';
  static const kDefaultName = 'Pengguna';

  final SharedPreferences _sp;

  List<CollectionItem> items = [];
  List<UpdateEntry> updates = []; // isi menu Terbaru, yang paling baru di atas
  bool refreshing = false; // lagi ngecek episode baru
  int updatesSeen = 0; // kapan terakhir buka menu Terbaru (ms), buat angka notif
  String genreQuery = ''; // genre yang diklik dari halaman detail
  int genreSeq = 0; // naik tiap ada klik genre baru
  ThemeMode themeMode = ThemeMode.system;
  int gridKoleksi = 0; // kolom per baris di Koleksi: 0 = otomatis, atau 2/3/4
  int gridCari = 0; // kolom per baris di Cari
  String profileName = kDefaultName;
  Uint8List? profilePic; // foto profil (PNG kecil), null = foto bawaan
  String cat = 'anime'; // tab aktif di Koleksi
  int? viewAid; // anime yang lagi dibuka detailnya dari Koleksi
  int? cariAid; // anime yang lagi dibuka detailnya dari Cari
  String? viewManga; // manga yang lagi dibuka detailnya dari Koleksi
  String? cariManga; // manga yang lagi dibuka detailnya dari Cari
  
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
    s.updatesSeen = sp.getInt(_kSeen) ?? 0;
    s.gridKoleksi = sp.getInt(_kGridKoleksi) ?? 0;
    s.gridCari = sp.getInt(_kGridCari) ?? 0;
    final nm = sp.getString(_kName)?.trim() ?? '';
    s.profileName = nm.isEmpty ? kDefaultName : nm;
    final ph = sp.getString(_kPhoto);
    if (ph != null && ph.isNotEmpty) {
      try {
        s.profilePic = base64Decode(ph);
      } catch (_) {
        // foto rusak -> pakai foto bawaan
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

  /// Jumlah kolom grid per baris. page: 'koleksi' atau 'cari'; n: 2, 3, atau 4.
  void setGridCols(String page, int n) {
    if (page == 'koleksi') {
      gridKoleksi = n;
      _sp.setInt(_kGridKoleksi, n);
    } else {
      gridCari = n;
      _sp.setInt(_kGridCari, n);
    }
    notifyListeners();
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
    final genres = <int, List<String>>{}; // id item -> genre (buat isi item lama)
    final fresh = <UpdateEntry>[];
    var ok = 0;
    try {
      final targets = items.where((x) => x.t == 'anime' && x.aid != null);
      for (final x in targets.toList()) {
        try {
          final d = await anilistDetail(x.aid!); // sengaja nggak lewat cache
          ok++;
          if (x.genres.isEmpty && d.genres.isNotEmpty) genres[x.id] = d.genres;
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
      // manga/manhwa/manhua: bandingkan jumlah chapter dengan pengecekan terakhir
      // (tiga judul sekaligus). Daftar chapter sekalian disimpan buat halaman detail.
      final mangaList = items
          .where((x) => x.t == 'manga' && x.mid != null)
          .toList();
      for (var i = 0; i < mangaList.length; i += 3) {
        await Future.wait(
          mangaList.skip(i).take(3).map((x) async {
            try {
              final chs = await mangaChapters(x.mid!);
              if (chs.isEmpty) return;
              ok++;
              MangaCache.saveChapters(x.mid!, chs);
              final n = chs.length;
              final old = x.eps;
              if (old == null || n != old) eps[x.id] = n;
              if (old != null && n > old) {
                final now = DateTime.now().millisecondsSinceEpoch;
                final take = n - old > 3 ? 3 : n - old; // maksimal 3 baris per judul
                for (final c in chs.sublist(n - take)) {
                  fresh.add(
                    UpdateEntry(
                      mid: x.mid,
                      title: x.n,
                      cover: x.cover,
                      ch: c.short,
                      ep: 0,
                      ts: now,
                    ),
                  );
                }
              }
            } catch (_) {
              // satu judul gagal dicek -> lanjut yang lain
            }
          }),
        );
      }
      if (eps.isNotEmpty || genres.isNotEmpty) {
        items = items
            .map(
              (x) => (eps.containsKey(x.id) || genres.containsKey(x.id))
                  ? x.copyWith(eps: eps[x.id], genres: genres[x.id])
                  : x,
            )
            .toList();
      }
      if (fresh.isNotEmpty) {
        updates = [...fresh.reversed, ...updates].take(100).toList();
        _persistUpdates();
      }
      if (eps.isNotEmpty || genres.isNotEmpty) _persist();
      if (ok > 0) {
        _sp.setInt(_kLastCheck, DateTime.now().millisecondsSinceEpoch);
      }
    } finally {
      refreshing = false;
      notifyListeners();
    }
    return fresh.length;
  }

  /// Cek otomatis pas app dibuka, tapi maksimal sejam sekali.
  Future<void> autoRefresh() async {
    final last = _sp.getInt(_kLastCheck) ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - last < 3600000) return;
    await refreshLibrary();
  }

  /// Jumlah episode baru yang belum dilihat (angka notif di menu Terbaru).
  int get unreadUpdates => updates.where((u) => u.ts > updatesSeen).length;

  void markUpdatesSeen() {
    if (unreadUpdates == 0) return;
    updatesSeen = DateTime.now().millisecondsSinceEpoch;
    _sp.setInt(_kSeen, updatesSeen);
    notifyListeners();
  }

  /// Hapus judul dari Koleksi (beserta barisnya di Terbaru).
  void removeItems(Set<int> ids) {
    final removed = items.where((x) => ids.contains(x.id)).toList();
    final gone = removed.map((x) => x.aid).whereType<int>().toSet();
    final goneM = removed.map((x) => x.mid).whereType<String>().toSet();
    items = items.where((x) => !ids.contains(x.id)).toList();
    if (gone.isNotEmpty || goneM.isNotEmpty) {
      updates = updates
          .where(
            (u) => u.mid != null ? !goneM.contains(u.mid) : !gone.contains(u.aid),
          )
          .toList();
      _persistUpdates();
    }
    _persist();
  }

  /// Klik genre di halaman detail: tutup detail, buka Koleksi, genre masuk ke kolom cari.
  void searchGenre(String genre) {
    viewAid = null;
    cariAid = null;
    genreQuery = genre;
    genreSeq++;
    notifyListeners();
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
          genres: a.genres,
        ),
        ...items,
      ];
    }
    _persist();
  }

  bool isFavManga(String mid) => items.any((x) => x.mid == mid);

  /// Favorit manga: sekali tekan masuk Koleksi (tab Manga/Hwa/Hua), tekan lagi keluar.
  void toggleFavManga(Manga m) {
    if (isFavManga(m.id)) {
      items = items.where((x) => x.mid != m.id).toList();
    } else {
      final now = DateTime.now().millisecondsSinceEpoch;
      items = [
        CollectionItem(
          id: now,
          t: 'manga',
          n: m.title,
          mid: m.id,
          cover: m.cover,
          ts: now,
          genres: m.genres,
        ),
        ...items,
      ];
    }
    _persist();
  }

  void setViewManga(String? mid) {
    if (mid == viewManga) return;
    viewManga = mid;
    notifyListeners();
  }

  void setCariManga(String? mid) {
    if (mid == cariManga) return;
    cariManga = mid;
    notifyListeners();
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

  void setThemeMode(ThemeMode m) {
    themeMode = m;
    _sp.setString(
      _kTheme,
      switch (m) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        _ => 'system',
      },
    );
    notifyListeners();
  }

  void toggleTheme(bool darkNow) {
    themeMode = darkNow ? ThemeMode.light : ThemeMode.dark;
    _sp.setString(_kTheme, darkNow ? 'light' : 'dark');
    notifyListeners();
  }

  /// Simpan nama dan foto profil. pic = null berarti foto dihapus.
  void setProfile(String name, Uint8List? pic) {
    final n = name.trim();
    profileName = n.isEmpty ? kDefaultName : n;
    profilePic = pic;
    _sp.setString(_kName, profileName);
    if (pic == null) {
      _sp.remove(_kPhoto);
    } else {
      _sp.setString(_kPhoto, base64Encode(pic));
    }
    notifyListeners();
  }

  String get _themeKey => switch (themeMode) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    _ => 'system',
  };

  /// Isi file backup: profil, koleksi, progres tonton/baca, dan pengaturan.
  Map<String, dynamic> exportBackup() => {
    'app': 'gattaper',
    'version': 1,
    'createdAt': DateTime.now().millisecondsSinceEpoch,
    'profil': {
      'nama': profileName,
      'foto': profilePic == null ? null : base64Encode(profilePic!),
    },
    'koleksi': items.map((e) => e.toJson()).toList(),
    'tonton': WatchStore.instance.toBackup(),
    'baca': ReadStore.instance.toBackup(),
    'kategori': CategoryStore.instance.toBackup(),
    'pengaturan': {
      'tema': _themeKey,
      'gridKoleksi': gridKoleksi,
      'gridCari': gridCari,
    },
  };

  /// Pulihkan dari isi file backup. Data sekarang diganti.
  Future<void> importBackup(Map<String, dynamic> j) async {
    if (j['app'] != 'gattaper') {
      throw const FormatException('Bukan file backup Gattaper');
    }
    // baca semuanya dulu; kalau ada yang rusak, data sekarang belum tersentuh
    final p = Map<String, dynamic>.from((j['profil'] as Map?) ?? const {});
    final ph = p['foto'];
    final pic = (ph is String && ph.isNotEmpty) ? base64Decode(ph) : null;
    final list = ((j['koleksi'] as List?) ?? const [])
        .map(
          (e) => CollectionItem.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    final set = Map<String, dynamic>.from((j['pengaturan'] as Map?) ?? const {});

    items = list;
    gridKoleksi = (set['gridKoleksi'] as num?)?.toInt() ?? 0;
    gridCari = (set['gridCari'] as num?)?.toInt() ?? 0;
    themeMode = switch ('${set['tema']}') {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _sp.setInt(_kGridKoleksi, gridKoleksi);
    _sp.setInt(_kGridCari, gridCari);
    _sp.setString(_kTheme, _themeKey);
    await WatchStore.instance.restoreBackup(j['tonton']);
    await ReadStore.instance.restoreBackup(j['baca']);
    await CategoryStore.instance.restoreBackup(j['kategori']);
    setProfile('${p['nama'] ?? ''}', pic);
    _persist(); // simpan koleksi + kabari layar
  }
}
