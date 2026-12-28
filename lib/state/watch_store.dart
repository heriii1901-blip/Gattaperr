import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WatchState {
  int aid = 0;
  int ep = 0;
  String title = '';
  String cover = '';
  int at = 0; // kapan terakhir diputar (0 = tidak masuk riwayat)
  double pos = 0;
  double dur = 0;
  bool done = false;
  bool seen = false; // pernah dibuka/diputar, walau progresnya belum kebaca

  double get progress => dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0;

  /// Isi garis progres: ikut posisi terakhir. Penuh kalau ditandai selesai manual
  /// tanpa pernah diputar.
  double get bar => dur > 0 ? progress : (done ? 1 : 0);
  
  Map<String, dynamic> toJson() => {
    'title': title,
    'cover': cover,
    'at': at,
    'pos': pos,
    'dur': dur,
    'done': done,
    'seen': seen,
  };
}

/// Progres dan riwayat tontonan, disimpan di perangkat.
class WatchStore extends ChangeNotifier {
  WatchStore._() {
    _load();
  }
  static final WatchStore instance = WatchStore._();
  static const _key = 'gattaper:watch';

  final Map<String, WatchState> _data = {};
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
      final id = k.split(':');
      _data[k] = WatchState()
        ..aid = int.parse(id[0])
        ..ep = int.parse(id[1])
        ..title = v['title'] ?? ''
        ..cover = v['cover'] ?? ''
        ..at = v['at'] ?? 0
        ..pos = (v['pos'] as num).toDouble()
        ..dur = (v['dur'] as num).toDouble()
        ..done = v['done'] == true
        ..seen =
            v['seen'] == true ||
            ((v['at'] ?? 0) as num) > 0 ||
            ((v['pos'] ?? 0) as num) > 0;
    });
  }

  /// Isi backup: semua progres tonton.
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

  WatchState? get(int aid, int ep) => _data['$aid:$ep'];

  WatchState _of(int aid, int ep) => _data.putIfAbsent(
    '$aid:$ep',
    () => WatchState()
      ..aid = aid
      ..ep = ep,
  );

  /// Satu baris per anime: episode yang paling baru diputar.
  List<WatchState> get history {
    final all = _data.values.where((w) => w.at > 0).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
    final seen = <int>{};
    return all.where((w) => seen.add(w.aid)).toList();
  }

  void record(int aid, int ep, String title, String cover) {
    _of(aid, ep)
      ..title = title
      ..cover = cover
      ..seen = true
      ..at = DateTime.now().millisecondsSinceEpoch;
    _persist();
  }

  void saveProgress(int aid, int ep, double pos, double dur) {
    final w = _of(aid, ep)
      ..pos = pos
      ..dur = dur
      ..seen = true
      ..at = DateTime.now().millisecondsSinceEpoch;
    if (dur > 0 && pos / dur >= 0.9) w.done = true;
    _persist();
  }

  void toggleDone(int aid, int ep) {
    final w = _of(aid, ep);
    w.done = !w.done;
    w.seen = w.done;
    w.pos = w.done ? w.dur : 0;
    _persist();
  }

  void removeHistory(int aid) {
    for (final w in _data.values) {
      if (w.aid == aid) w.at = 0;
    }
    _persist();
  }

  void _persist() {
    _sp?.setString(_key, jsonEncode(_data));
    notifyListeners();
  }
}
