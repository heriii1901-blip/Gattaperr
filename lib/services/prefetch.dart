import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import 'sources/manga/hub.dart' show coverHeaders;

/// Cache cover di disk: lebih lama dan lebih banyak dari bawaan (30 hari, 200 gambar).
final CacheManager kCoverCache = CacheManager(
  Config(
    'gattaper_covers',
    stalePeriod: const Duration(days: 90),
    maxNrOfCacheObjects: 1500,
  ),
);

final _asked = <String>{};

/// Unduh cover ke cache di belakang layar, tanpa menunggu kartunya muncul di layar.
/// Satu URL cuma diminta sekali per sesi.
void prefetchCovers(Iterable<String> urls, {int max = 12}) {
  var n = 0;
  for (final u in urls) {
    if (n >= max) break;
    if (u.isEmpty || !_asked.add(u)) continue;
    n++;
    final stream = CachedNetworkImageProvider(
      u,
      headers: coverHeaders(u),
      cacheManager: kCoverCache,
    ).resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener(
      (_, __) => stream.removeListener(l),
      onError: (_, __) => stream.removeListener(l),
    );
    stream.addListener(l);
  }
}
