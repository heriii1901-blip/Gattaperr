import '../data/media_models.dart';
import 'sources/anilist.dart';

/// Anime Jepang yang episodenya baru tayang, urut dari yang paling baru.
/// Datanya dari AniList, jadi kartu langsung bisa dibuka tanpa dicocokkan dulu.
Future<List<SearchItem>> latestAnime() => anilistRecent();
