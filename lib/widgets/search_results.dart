import 'package:material_ui/material_ui.dart';

import '../data/media_models.dart';
import '../state/search_model.dart';
import '../theme.dart';
import 'anime_card.dart';
import 'common.dart';
import 'media_grid.dart' show animeGridDelegate;

const _gridAnime = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 150,
  childAspectRatio: 2 / 3,
  mainAxisSpacing: 10,
  crossAxisSpacing: 10,
);

/// Hasil pencarian online: grid cover (anime), grid ala Pinterest (video & foto),
/// plus kondisi loading / kosong / error.
class SearchResults extends StatelessWidget {
  final String type;
  final CatState state;
  final void Function(SearchItem) onOpen;
  final int cols; // kolom per baris (0 = otomatis)
  const SearchResults({
    super.key,
    required this.type,
    required this.state,
    required this.onOpen,
    this.cols = 0,
  });

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    const pad = EdgeInsets.fromLTRB(20, 4, 20, kNavSpace);

    Widget msg(String t) => Center(
      child: Text(
        t,
        style: TextStyle(color: g.mu),
        textAlign: TextAlign.center,
      ),
    );

    if (state.status == SearchStatus.loading) return _Skeleton(type: type);
    if (state.status == SearchStatus.error) {
      return msg('Gagal memuat hasil. Cek koneksi lalu coba lagi.');
    }
    if (state.items.isEmpty) return msg('Tidak ada hasil.');

    final note = state.failed.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Sumber gagal dimuat: ${state.failed.join(', ')}',
              style: TextStyle(color: g.mu, fontSize: 12),
            ),
          );

    if (type == 'anime' || type == 'manga') {
      return ListView(
        padding: pad,
        children: [
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: animeGridDelegate(cols),
            itemCount: state.items.length,
            itemBuilder: (_, i) {
              final d = state.items[i];
              return AnimeCard(
                title: d.title,
                cover: d.cover,
                badge: d.sub,
                onTap: () => onOpen(d),
              );
            },
          ),
          note,
        ],
      );
    }

    return ListView(
      padding: pad,
      children: [
        Masonry(
          children: [
            for (final d in state.items)
              _MediaResult(item: d, video: type == 'video'),
          ],
        ),
        note,
      ],
    );
  }
}

class _MediaResult extends StatelessWidget {
  final SearchItem item;
  final bool video;
  const _MediaResult({required this.item, required this.video});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final r = item.ratio.clamp(0.5, 2.5).toDouble();
    return GestureDetector(
      onTap: () => openUrl(item.url),
      child: AspectRatio(
        aspectRatio: r,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(decoration: BoxDecoration(color: g.sf)),
              if (item.cover.isNotEmpty)
                Image.network(
                  item.cover,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              if (video)
                const Center(
                  child: Icon(
                    Icons.play_circle_outline_rounded,
                    size: 36,
                    color: Colors.white,
                  ),
                ),
              if (video && item.sub.isNotEmpty)
                Positioned(top: 8, right: 8, child: MiniBadge(item.sub)),
              if (item.title.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: CaptionOverlay(item.title),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  final String type;
  const _Skeleton({required this.type});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    const pad = EdgeInsets.fromLTRB(20, 4, 20, kNavSpace);
    Widget box(double ratio) => AspectRatio(
      aspectRatio: ratio,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: g.sf,
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
    if (type == 'anime' || type == 'manga') {
      return GridView.builder(
        padding: pad,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: _gridAnime,
        itemCount: 6,
        itemBuilder: (_, __) => box(2 / 3),
      );
    }
    return ListView(
      padding: pad,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        Masonry(
          children: [for (var i = 0; i < 6; i++) box(i.isOdd ? 1 / 1.3 : 1)],
        ),
      ],
    );
  }
}
