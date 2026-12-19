import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../theme.dart';
import 'anime_card.dart';
import 'common.dart';

/// Grid cover anime. cols = 2/3/4 (pilihan user); 0 = otomatis seperti dulu.
SliverGridDelegate animeGridDelegate(int cols) => cols > 0
    ? SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        childAspectRatio: 2 / 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      )
    : const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 150,
        childAspectRatio: 2 / 3,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      );

/// Isi menu titik tiga: judul + pilihan 2/3/4 kolom. Nilai yang dikirim: 'cols:3', dst.
List<PopupMenuEntry<String>> gridColsMenuItems(int current) => [
  const PopupMenuItem<String>(enabled: false, child: Text('Kolom per baris')),
  for (final n in const [2, 3, 4])
    CheckedPopupMenuItem<String>(
      value: 'cols:$n',
      checked: current == n,
      child: Text('$n kolom'),
    ),
];

/// Isi tab Koleksi: anime = grid cover, foto = lembaran dikipas, video = grid ala Pinterest.
class MediaGrid extends StatelessWidget {
  final String type;
  final List<CollectionItem> list;
  final void Function(int aid)? onOpen;
  final void Function(String mid)? onOpenManga;
  final Set<int> selected; // id item yang lagi dipilih (mode seleksi)
  final void Function(CollectionItem)? onSelect;
  final int cols; // kolom per baris (0 = otomatis)
  const MediaGrid({
    super.key,
    required this.type,
    required this.list,
    this.onOpen,
    this.onOpenManga,
    this.selected = const {},
    this.onSelect,
    this.cols = 0,
  });

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    if (list.isEmpty) {
      return Center(
        child: Text('Belum ada isinya.', style: TextStyle(color: g.mu)),
      );
    }
    const pad = EdgeInsets.fromLTRB(20, 4, 20, kNavSpace);

    if (type == 'anime' || type == 'manga') {
      return GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: pad,
        gridDelegate: animeGridDelegate(cols),
        itemCount: list.length,
        itemBuilder: (_, i) {
          final d = list[i];
          final aid = d.aid;
          return AnimeCard(
            title: d.n,
            cover: d.cover,
            badge: d.seasons.length > 1 ? '${d.seasons.length} season' : null,
            selected: selected.contains(d.id),
            // lagi mode seleksi: tap = pilih/batal pilih; tahan lama = mulai seleksi
            onTap: selected.isNotEmpty
                ? () => onSelect?.call(d)
                : d.t == 'manga'
                ? (d.mid == null ? null : () => onOpenManga?.call(d.mid!))
                : (aid == null ? null : () => onOpen?.call(aid)),
            onLongPress: onSelect == null ? null : () => onSelect!(d),
          );
        },
      );
    }

    if (type == 'foto') {
      return GridView.builder(
        padding: pad,
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 170,
          childAspectRatio: .9,
          mainAxisSpacing: 14,
          crossAxisSpacing: 10,
        ),
        itemCount: list.length,
        itemBuilder: (_, i) => _PhotoStack(item: list[i]),
      );
    }

    return ListView(
      padding: pad,
      children: [
        Masonry(children: [for (final d in list) _VideoTile(item: d)]),
      ],
    );
  }
}

/// Foto ditampilkan seperti lembaran uang yang dijejer/dikipas.
class _PhotoStack extends StatelessWidget {
  final CollectionItem item;
  const _PhotoStack({required this.item});

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final k = math.min(item.c, 5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < k; i++)
                Transform.rotate(
                  angle: ((i - (k - 1) / 2) * 3) * math.pi / 180,
                  child: FractionallySizedBox(
                    widthFactor: .72,
                    heightFactor: .86,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: coverGradient('${item.n}$i'),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .25),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          item.n,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: g.tx,
          ),
        ),
        Text('${item.c} lembar', style: TextStyle(fontSize: 11, color: g.mu)),
      ],
    );
  }
}

class _VideoTile extends StatelessWidget {
  final CollectionItem item;
  const _VideoTile({required this.item});

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1 / item.h,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(gradient: coverGradient(item.n)),
          ),
          const Center(
            child: Icon(
              Icons.play_circle_outline_rounded,
              size: 36,
              color: Colors.white,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: CaptionOverlay(item.n),
          ),
        ],
      ),
    ),
  );
}
