import '../../data/media_models.dart';
import 'mangadex.dart';

/// Satu web sumber manga/manhwa/manhua. find() dipakai Cari (page mulai dari 1, isi maks 50),
/// filters() isi lembar Filter (genre, tema, dst) milik sumber itu.
class MangaSite {
  final String name;
  final Future<List<SearchItem>> Function(
    String q,
    List<String> tags,
    String sort, // match | popular | score | newest
    int page,
  )
  find;
  final Future<Map<String, List<String>>> Function() filters;
  const MangaSite(this.name, this.find, this.filters);
}

/// Nambah web manga baru = bikin scraper-nya (kembalikan SearchItem dengan source = nama situs),
/// lalu tambah satu baris di sini. Sumber pertama = bawaan.
final List<MangaSite> kMangaSites = [
  MangaSite(
    'MangaDex',
    (q, tags, sort, page) =>
        mdFind(q, tags: tags, sort: sort, offset: (page - 1) * kMdFindPage),
    mdFilterSections,
  ),
];

MangaSite mangaSiteOf(String name) =>
    kMangaSites.firstWhere((s) => s.name == name, orElse: () => kMangaSites.first);
