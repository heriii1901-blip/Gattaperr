import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Category {
  final String id;
  final String name;
  const Category(this.id, this.name);
}

/// Kategori Koleksi ala TachiyomiSY. "Anime" dan "Manga/Hwa/Hua" bawaan:
/// cuma bisa dipindah posisinya, isinya otomatis menurut jenis judul.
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

  static bool isBuiltIn(String id) => id == 'anime' || id == 'manga';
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
    if (data is Map) {
      for (final c in (data['list'] as List?) ?? const []) {
        list.add(Category('${c['id']}', '${c['name']}'));
      }
      for (final e in ((data['members'] as Map?) ?? const {}).entries) {
        _members['${e.key}'] = {for (final x in e.value as List) '$x'};
      }
    }
    for (final b in _builtIn) {
      if (!list.any((c) => c.id == b.id)) list.add(b);
    }
  }

  Map<String, dynamic> toBackup() => {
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

  Set<String> of(String item) => _members[item] ?? const {};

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
    if (isBuiltIn(id)) return;
    list = [for (final c in list) c.id == id ? Category(id, name) : c];
    _save();
  }

  void remove(String id) {
    if (isBuiltIn(id)) return;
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
