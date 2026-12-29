import 'package:material_ui/material_ui.dart';
import '../widgets/select_bar.dart';

import '../state/app_store.dart';
import '../state/watch_store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/manga_history.dart';
import '../services/resume.dart';
import 'anime_detail_page.dart';

const _bln = [
  'JAN', 'FEB', 'MAR', 'APR', 'MEI', 'JUN',
  'JUL', 'AGU', 'SEP', 'OKT', 'NOV', 'DES',
];

String _two(int x) => x.toString().padLeft(2, '0');
String _clock(double s) => '${_two(s ~/ 60)}:${_two(s.toInt() % 60)}';

class RiwayatPage extends StatefulWidget {
  final AppStore store;
  const RiwayatPage({super.key, required this.store});

  @override
  State<RiwayatPage> createState() => _RiwayatPageState();
}

class _RiwayatPageState extends State<RiwayatPage> {
  int _tab = 0;
  final _pc = PageController(); // geser ke samping = ganti tab
  final Set<int> _sel = {}; // id anime yang lagi dipilih (mode seleksi)

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _open(int aid) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (ctx) => Scaffold(
        body: SafeArea(
          child: AnimeDetailPage(
            aid: aid,
            store: widget.store,
            onBack: () => Navigator.of(ctx).pop(),
          ),
        ),
      ),
    ),
  );

  Future<void> _resume(WatchState w) async {
    final ok = await resumeAnime(context, w);
    if (!ok && mounted) _open(w.aid);
  }

  void _toggle(int aid) {
    setState(() {
      if (!_sel.add(aid)) _sel.remove(aid);
    });
  }

  Future<void> _deleteSel() async {
    final ok = await confirmDelete(
      context,
      'Hapus ${_sel.length} anime dari riwayat?',
    );
    if (!ok || !mounted) return;
    for (final aid in _sel.toList()) {
      WatchStore.instance.removeHistory(aid);
    }
    setState(_sel.clear);
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Material(
      color: Colors.transparent,
      child: Column(
        children: [
          Container(
            height: 44,
            margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: g.sf,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Stack(
              children: [
                AnimatedAlign(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  alignment: _tab == 0
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: .5,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: g.ac2,
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final (i, label) in ['Anime', 'Manga/Hwa/Hua'].indexed)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            setState(() {
                              _tab = i;
                              _sel.clear();
                            });
                            _pc.animateToPage(
                              i,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOutCubic,
                            );
                          },
                          child: Center(
                            child: Text(
                              label,
                              style: TextStyle(
                                color: _tab == i ? g.ac : g.mu,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pc,
              onPageChanged: (i) => setState(() {
                _tab = i;
                _sel.clear();
              }),
              children: [
                _animeHistory(g),
                MangaHistory(store: widget.store),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _animeHistory(GColors g) => ListenableBuilder(
    listenable: WatchStore.instance,
    builder: (context, _) {
      final list = WatchStore.instance.history;
      if (list.isEmpty) {
        return Center(
          child: Text('Riwayat kosong.', style: TextStyle(color: g.mu)),
        );
      }
      final listView = ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, kNavSpace),
        itemCount: list.length,
        itemBuilder: (_, i) {
          String day(int at) {
            final t = DateTime.fromMillisecondsSinceEpoch(at);
            return '${_two(t.day)} ${_bln[t.month - 1]} ${t.year}';
          }

          final w = list[i];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (i == 0 || day(list[i - 1].at) != day(w.at))
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: g.ac, width: 4)),
                  ),
                  child: Text(
                    day(w.at),
                    style: TextStyle(
                      color: g.tx,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              _row(w, g),
            ],
          );
        },
      );
      return Column(
        children: [
          if (_sel.isNotEmpty)
            SelectBar(
              count: _sel.length,
              onClose: () => setState(_sel.clear),
              onAll: () => setState(() => _sel.addAll(list.map((w) => w.aid))),
              onDelete: _deleteSel,
            )
          else
            const SizedBox.shrink(),
          Expanded(child: listView),
        ],
      );
    },
  );

  Widget _row(WatchState w, GColors g) {
    final t = DateTime.fromMillisecondsSinceEpoch(w.at);
    final selecting = _sel.isNotEmpty;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      // lagi mode seleksi: tap = pilih/batal pilih; tahan lama = mulai seleksi
      onTap: selecting ? () => _toggle(w.aid) : () => _resume(w),
      onLongPress: () => _toggle(w.aid),
      onSecondaryTap: () => _toggle(w.aid),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            GestureDetector(
              onTap: () => selecting ? _toggle(w.aid) : _open(w.aid),
              child: SizedBox(
                width: 66,
                height: 94,
                child: CoverBox(name: w.title, url: w.cover, radius: 10),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          w.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: g.tx,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${_two(t.hour)}:${_two(t.minute)}',
                        style: TextStyle(color: g.mu, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: g.sf,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Episode ${w.ep}',
                              style: TextStyle(color: g.tx, fontSize: 12),
                            ),
                            Text(
                              w.dur > 0
                                  ? '${_clock(w.pos)} / ${_clock(w.dur)}'
                                  : '--:--',
                              style: TextStyle(color: g.mu, fontSize: 12),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: w.bar,
                          minHeight: 3,
                          color: g.ac,
                          backgroundColor: g.ln,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (selecting) ...[
              const SizedBox(width: 12),
              SelectCircle(on: _sel.contains(w.aid)),
            ],
          ],
        ),
      ),
    );
  }
}
