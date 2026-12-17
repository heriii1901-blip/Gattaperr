import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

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

class MangaHistory extends StatefulWidget {
  const MangaHistory({super.key});

  @override
  State<MangaHistory> createState() => _MangaHistoryState();
}

class _MangaHistoryState extends State<MangaHistory> {
  Future<void> _delete(_Manga m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus ${m.title} dari riwayat?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(() => _items.remove(m));
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavSpace),
      children: [
        Text(
          '1 hari yang lalu',
          style: TextStyle(color: g.mu, fontWeight: FontWeight.w700),
        ),
        for (final m in _items)
          InkWell(
            onLongPress: () => _delete(m),
            onSecondaryTap: () => _delete(m),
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
                  if (!m.fav)
                    IconButton(
                      onPressed: () => setState(() => m.fav = true),
                      icon: const Icon(Icons.favorite_border_rounded),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
