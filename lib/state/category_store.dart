import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Category {
  final String id;
  final String name;
  const Category(this.id, this.name);
}

/// Kategori Koleksi ala TachiyomiSY. "Anime" dan "Manga/Hwa/Hua" cuma kategori
/// awal: bisa diganti nama dan dihapus. Judul yang belum diatur ikut default
/// menurut jenisnya.
class CategoryStore extends ChangeNotifier {
  CategoryStore._();
  static final CategoryStore instance = CategoryStore._();
  static const _key = 'gattaper:categories';
  static const _builtIn = [
    Category('anime', 'Anime'),
    Category('manga', 'Manga/Hwa/Hua'),
  ];

  SharedPreferences? _sp;
  List<Category> list = [..._builtIn];
  final Map<String, Set<String>> _members = {}; // judul -> id kategori

  static String keyOf({int? aid, String? mid}) =>
      mid != null ? 'm:$mid' : 'a:$aid';

  Future<void> load() async {
    _sp = await SharedPreferences.getInstance();
    try {
      _fill(jsonDecode(_sp!.getString(_key) ?? '{}'));
    } catch (_) {
      // data rusak -> pakai bawaan
    }
  }

  void _fill(Object? data) {
    list = [];
    _members.clear();
    var saved = false;
    if (data is Map && data['list'] is List) {
      saved = true;
      for (final c in data['list'] as List) {
        list.add(Category('${c['id']}', '${c['name']}'));
      }
      for (final e in ((data['members'] as Map?) ?? const {}).entries) {
        final key = '${e.key}';
        _members[key] = {
          for (final x in e.value as List) '$x',
          // data versi lama: default belum dicatat, jadi ditambahkan
          if (data['v'] != 2) _typeOf(key),
        };
      }
    }
    if (!saved || list.isEmpty) list = [..._builtIn];
  }

  Map<String, dynamic> toBackup() => {
    'v': 2,
    'list': [
      for (final c in list) {'id': c.id, 'name': c.name},
    ],
    'members': {for (final e in _members.entries) e.key: e.value.toList()},
  };

  Future<void> restoreBackup(Object? data) async {
    _sp ??= await SharedPreferences.getInstance();
    _fill(data);
    _save();
  }

  static String _typeOf(String item) =>
      item.startsWith('m:') ? 'manga' : 'anime';

  /// Kategori default judul ini. Kalau defaultnya sudah dihapus, pakai yang pertama.
  Set<String> defaultOf(String item) {
    final d = _typeOf(item);
    return {list.any((c) => c.id == d) ? d : list.first.id};
  }

  Set<String> of(String item) {
    final ids = {
      for (final id in _members[item] ?? const <String>{})
        if (list.any((c) => c.id == id)) id,
    };
    return ids.isEmpty ? defaultOf(item) : ids;
  }

  void setOf(String item, Set<String> ids) {
    if (ids.isEmpty) {
      _members.remove(item);
    } else {
      _members[item] = {...ids};
    }
    _save();
  }

  void add(String name) {
    list.add(Category('c${DateTime.now().millisecondsSinceEpoch}', name));
    _save();
  }

  void rename(String id, String name) {
    list = [for (final c in list) c.id == id ? Category(id, name) : c];
    _save();
  }

  void remove(String id) {
    if (list.length <= 1) return; // minimal harus ada satu kategori
    list.removeWhere((c) => c.id == id);
    for (final s in _members.values) {
      s.remove(id);
    }
    _members.removeWhere((_, s) => s.isEmpty);
    _save();
  }

  void move(int from, int to) {
    if (to > from) to--;
    list.insert(to, list.removeAt(from));
    _save();
  }

  void _save() {
    _sp?.setString(_key, jsonEncode(toBackup()));
    notifyListeners();
  }
}
