/// Satu judul manga/manhwa/manhua (dari MangaDex).
class Manga {
  final String id;
  final String title;
  final String cover;
  final String status;
  final String description;
  final List<String> genres;
  final String author;
  final String artist;
  const Manga({
    required this.id,
    required this.title,
    this.cover = '',
    this.status = '',
    this.description = '',
    this.genres = const [],
    this.author = '',
    this.artist = '',
  });
}

/// Satu chapter. number kosong = oneshot/ekstra.
class MangaChapter {
  final String id;
  final String title;
  final String number;
  final String lang; // id / en
  final DateTime? at;
  const MangaChapter({
    required this.id,
    this.title = '',
    this.number = '',
    this.lang = '',
    this.at,
  });

  /// Pendek: "Bab 12" atau "Oneshot".
  String get short => number.isEmpty ? 'Oneshot' : 'Bab $number';

  /// Lengkap: "Bab 12 - Judul chapter".
  String get label => title.isEmpty ? short : '$short - $title';
}
