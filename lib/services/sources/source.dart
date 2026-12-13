import '../../data/media_models.dart';

/// Satu sumber pencarian: nama + fungsi search(q).
class Source {
  final String name;
  final Future<List<SearchItem>> Function(String q) search;
  const Source(this.name, this.search);
}
