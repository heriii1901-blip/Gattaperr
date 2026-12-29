import 'package:material_ui/material_ui.dart';

import '../data/manga_models.dart';
import '../data/models.dart';
import '../screens/manga_detail_page.dart';
import '../services/resume.dart';
import '../state/app_store.dart';
import '../state/read_store.dart';
import '../theme.dart';
import 'common.dart';
import 'select_bar.dart';

/// Riwayat manga/manhwa/manhua. Tahan lama = mode seleksi, bulatan di kanan, tombol hapus di atas.
class MangaHistory extends StatefulWidget {
  final AppStore store;
  const MangaHistory({super.key, required this.store});

  @override
  State<MangaHistory> createState() => _MangaHistoryState();
}

class _MangaHistoryState extends State<MangaHistory> {
  final Set<String> _sel = {}; // id judul yang lagi dipilih

  void _toggle(String mid) {
    setState(() {
      if (!_sel.add(mid)) _sel.remove(mid);
    });
  }

  Future<void> _deleteSel() async {
    final ok = await confirmDelete(
      context,
      'Hapus ${_sel.length} judul dari riwayat?',
    );
    if (!ok || !mounted) return;
    for (final id in _sel) {
      ReadStore.instance.removeHistory(id);
    }
    setState(_sel.clear);
  }

  void _open(String mid) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          body: SafeArea(
            child: MangaDetailPage(
              mid: mid,
              store: widget.store,
              onBack: () => Navigator.of(ctx).pop(),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _resume(String mid) async {
    final ok = await resumeManga(context, mid);
    if (!ok && mounted) _open(mid);
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([ReadStore.instance, widget.store]),
      builder: (context, _) {
        final items = ReadStore.instance.history;
        final selecting = _sel.isNotEmpty;
        return Column(
          children: [
            if (selecting)
              SelectBar(
                count: _sel.length,
                onClose: () => setState(_sel.clear),
                onAll: () => setState(() => _sel.addAll(items.map((m) => m.mid))),
                onDelete: _deleteSel,
              ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'Belum ada manga yang dibaca.',
                        style: TextStyle(color: g.mu),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavSpace),
                      children: [
                        for (final m in items)
                          InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => selecting ? _toggle(m.mid) : _resume(m.mid),
                            onLongPress: () => _toggle(m.mid),
                            onSecondaryTap: () => _toggle(m.mid),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  GestureDetector(
                                    onTap: () => selecting
                                        ? _toggle(m.mid)
                                        : _open(m.mid),
                                    child: SizedBox(
                                      width: 56,
                                      height: 84,
                                      child: CoverBox(
                                        name: m.title,
                                        url: m.cover,
                                        radius: 6,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                        Text(
                                          '${m.lastLabel} • ${ago(m.at)}',
                                          style: TextStyle(color: g.mu),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (selecting)
                                    SelectCircle(on: _sel.contains(m.mid))
                                  else if (!widget.store.isFavManga(m.mid))
                                    IconButton(
                                      tooltip: 'Favorit',
                                      onPressed: () => widget.store.toggleFavManga(
                                        Manga(
                                          id: m.mid,
                                          title: m.title,
                                          cover: m.cover,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.favorite_border_rounded,
                                      ),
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
      },
    );
  }
}
