import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WatchState {
  final double pos; // detik terakhir
  final double dur; // durasi total
  final bool done;
  const WatchState({this.pos = 0, this.dur = 0, this.done = false});

  double get progress => dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0;
}

/// Progres tonton per episode, disimpan di perangkat.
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
    final raw = _sp!.getString(_key);
    if (raw == null) return;
    try {
      (jsonDecode(raw) as Map<String, dynamic>).forEach((k, v) {
        _data[k] = WatchState(
          pos: (v['pos'] as num).toDouble(),
          dur: (v['dur'] as num).toDouble(),
          done: v['done'] == true,
        );
      });
    } catch (_) {
      // data rusak -> mulai kosong
    }
    notifyListeners();
  }

  WatchState? get(int aid, int ep) => _data['$aid:$ep'];

  void saveProgress(int aid, int ep, double pos, double dur) {
    final wasDone = get(aid, ep)?.done ?? false;
    _data['$aid:$ep'] = WatchState(
      pos: pos,
      dur: dur,
      done: wasDone || pos / dur >= 0.9,
    );
    _persist();
  }

  void toggleDone(int aid, int ep) {
    if (get(aid, ep)?.done ?? false) {
      _data.remove('$aid:$ep');
    } else {
      _data['$aid:$ep'] = const WatchState(done: true);
    }
    _persist();
  }

  void _persist() {
    _sp?.setString(
      _key,
      jsonEncode(
        _data.map(
          (k, v) =>
              MapEntry(k, {'pos': v.pos, 'dur': v.dur, 'done': v.done}),
        ),
      ),
    );
    notifyListeners();
  }
}
