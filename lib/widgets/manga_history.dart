import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';
import 'select_bar.dart';

class _Manga {
  final String title;
  final String info;
  bool fav;
  _Manga(this.title, this.info, {this.fav = false});
}

// Data contoh, nanti diganti sumber manga asli
final _items = [
  _Manga('Majo to Youhei', 'Bab 49 - 20.51', fav: true),
  _Manga('Utsurou Kanojo-tachi', 'Bab 7 - 20.51'),
  _Manga('In Her Eyes', 'Bab 1 - 14.34'),
];

/// Riwayat manga/manhwa/manhua. Tahan lama = mode seleksi, bulatan di kanan, tombol hapus di atas.
class MangaHistory extends StatefulWidget {
  const MangaHistory({super.key});

  @override
  State<MangaHistory> createState() => _MangaHistoryState();
}

class _MangaHistoryState extends State<MangaHistory> {
  final Set<String> _sel = {}; // judul yang lagi dipilih

  void _toggle(_Manga m) {
    setState(() {
      if (!_sel.add(m.title)) _sel.remove(m.title);
    });
  }

  Future<void> _deleteSel() async {
    final ok = await confirmDelete(
      context,
      'Hapus ${_sel.length} judul dari riwayat?',
    );
    if (!ok || !mounted) return;
    setState(() {
      _items.removeWhere((m) => _sel.contains(m.title));
      _sel.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    final selecting = _sel.isNotEmpty;
    return Column(
      children: [
        if (selecting)
          SelectBar(
            count: _sel.length,
            onClose: () => setState(_sel.clear),
            onAll: () => setState(() => _sel.addAll(_items.map((m) => m.title))),
            onDelete: _deleteSel,
          )
        else
          const SizedBox.shrink(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavSpace),
            children: [
              Text(
                '1 hari yang lalu',
                style: TextStyle(color: g.mu, fontWeight: FontWeight.w700),
              ),
              for (final m in _items)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: selecting ? () => _toggle(m) : null,
                  onLongPress: () => _toggle(m),
                  onSecondaryTap: () => _toggle(m),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 56,
                          height: 84,
                          child: CoverBox(name: m.title, radius: 6),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: g.tx,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(m.info, style: TextStyle(color: g.mu)),
                            ],
                          ),
                        ),
                        if (selecting)
                          SelectCircle(on: _sel.contains(m.title))
                        else if (!m.fav)
                          IconButton(
                            onPressed: () => setState(() => m.fav = true),
                            icon: const Icon(Icons.favorite_border_rounded),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
