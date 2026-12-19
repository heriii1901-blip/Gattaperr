/// Hasil pencarian online (anime / video / foto).
class SearchItem {
  final String id;
  final String type;
  final String title;
  final String cover;
  final String url;
  final String sub;
  final String source;
  final int? aid; // id AniList, cuma buat anime
  final double ratio; // lebar / tinggi gambar

  const SearchItem({
    required this.id,
    required this.type,
    required this.title,
    required this.cover,
    this.url = '',
    this.sub = '',
    this.source = '',
    this.aid,
    this.ratio = 1,
  });
}

class StreamLink {
  final String site;
  final String url;
  const StreamLink(this.site, this.url);
}

class NextEp {
  final int episode;
  final int airingAt; // detik (unix)
  const NextEp(this.episode, this.airingAt);
}

/// Detail anime dari AniList.
class AnimeDetailData {
  final int aid;
  final int? malId;
  final String title;
  final String altTitle;
  final String cover;
  final String description;
  final List<String> genres;
  final List<String> studios;
  final String source;
  final String status;
  final String format;
  final int? year;
  final int? episodes;
  final int? score;
  final NextEp? nextEp;
  final List<StreamLink> streams;
  final List<String> synonyms;

  const AnimeDetailData({
    required this.aid,
    this.malId,
    required this.title,
    this.altTitle = '',
    this.cover = '',
    this.description = '',
    this.genres = const [],
    this.studios = const [],
    this.source = '',
    this.status = '',
    this.format = '',
    this.year,
    this.episodes,
    this.score,
    this.nextEp,
    this.streams = const [],
    this.synonyms = const [],
  });
}

class EpisodeItem {
  final int no;
  final String title;
  final String aired;
  final bool filler;
  const EpisodeItem({
    required this.no,
    this.title = '',
    this.aired = '',
    this.filler = false,
  });
}

class EpisodePage {
  final List<EpisodeItem> items;
  final bool hasNext;
  final String from;
  const EpisodePage(this.items, this.hasNext, this.from);
}
