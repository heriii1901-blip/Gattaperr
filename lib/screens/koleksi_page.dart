import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../theme.dart';
import '../widgets/media_grid.dart';
import 'anime_detail_page.dart';

/// Menu Koleksi: anime & manga favorit. Ada cari, urutkan, dan titik tiga (perbarui) kayak Tachiyomi.
/// Klik anime -> halaman detail. Tarik ke bawah (atau titik tiga > Perbarui) buat cek episode baru.
class KoleksiPage extends StatefulWidget {
  final AppStore store;
  const KoleksiPage({super.key, required this.store});

  @override
  State<KoleksiPage> createState() => _KoleksiPageState();
}

class _KoleksiPageState extends State<KoleksiPage> {
  static const _tabs = {'anime': 'Anime', 'manga': 'Manga/Hwa/Hua'};
  static const _sorts = {
    'baru': 'Terakhir ditambahkan',
    'lama': 'Pertama ditambahkan',
    'az': 'Judul A-Z',
    'za': 'Judul Z-A',
  };

  final _field = TextEditingController();
  bool _searching = false;
  String _q = '';
  String _sort = 'baru';

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _q = '';
        _field.clear();
      }
    });
  }

  Future<void> _refresh() async {
    final n = await widget.store.refreshLibrary();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          n > 0
              ? '$n episode baru, cek menu Terbaru'
              : 'Belum ada episode baru',
        ),
      ),
    );
  }

  List<CollectionItem> _listFor(String key) {
    final q = _q.trim().toLowerCase();
    final l = widget.store.items
        .where((d) => d.t == key && (q.isEmpty || d.n.toLowerCase().contains(q)))
        .toList();
    switch (_sort) {
      case 'lama':
        l.sort((a, b) => a.ts.compareTo(b.ts));
      case 'az':
        l.sort((a, b) => a.n.toLowerCase().compareTo(b.n.toLowerCase()));
      case 'za':
        l.sort((a, b) => b.n.toLowerCase().compareTo(a.n.toLowerCase()));
      default:
        l.sort((a, b) => b.ts.compareTo(a.ts));
    }
    return l;
  }

  Widget _header(BuildContext context) {
    final g = GColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 10),
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            Expanded(
              child: _searching
                  ? TextField(
                      controller: _field,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Cari di $kNameKoleksi...',
                        hintStyle: TextStyle(color: g.mu),
                        border: InputBorder.none,
                      ),
                      style: const TextStyle(fontSize: 17),
                      onChanged: (v) => setState(() => _q = v),
                    )
                  : Text(
                      kNameKoleksi,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
            ),
            IconButton(
              tooltip: _searching ? 'Tutup pencarian' : 'Cari',
              icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
              onPressed: _toggleSearch,
            ),
            PopupMenuButton<String>(
              tooltip: 'Urutkan',
              icon: const Icon(Icons.sort_rounded),
              onSelected: (v) => setState(() => _sort = v),
              itemBuilder: (_) => [
                for (final e in _sorts.entries)
                  CheckedPopupMenuItem<String>(
                    value: e.key,
                    checked: _sort == e.key,
                    child: Text(e.value),
                  ),
              ],
            ),
            PopupMenuButton<String>(
              tooltip: 'Lainnya',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (v) {
                if (v == 'refresh') _refresh();
              },
              itemBuilder: (_) => const [
                PopupMenuItem<String>(
                  value: 'refresh',
                  child: Text('Perbarui $kNameKoleksi'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final store = widget.store;
      final view = store.viewAid;
      if (view != null) {
        return AnimeDetailPage(
          aid: view,
          store: store,
          onBack: () => store.setView(null),
        );
      }
      final g = GColors.of(context);
      return DefaultTabController(
        length: _tabs.length,
        initialIndex: _tabs.keys.toList().indexOf(store.cat) < 0
            ? 0
            : _tabs.keys.toList().indexOf(store.cat),
        child: Column(
          children: [
            _header(context),
            if (store.refreshing) const LinearProgressIndicator(minHeight: 2),
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final label in _tabs.values) Tab(text: label)],
              onTap: (i) => store.setCat(_tabs.keys.elementAt(i)),
            ),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final key in _tabs.keys)
                    Builder(
                      builder: (_) {
                        final list = _listFor(key);
                        if (key != 'anime') {
                          return Center(
                            child: Text(
                              'Belum ada isinya.',
                              style: TextStyle(color: g.mu),
                            ),
                          );
                        }
                        if (list.isEmpty && _q.trim().isNotEmpty) {
                          return Center(
                            child: Text(
                              'Nggak ketemu.',
                              style: TextStyle(color: g.mu),
                            ),
                          );
                        }
                        return RefreshIndicator(
                          onRefresh: _refresh,
                          child: MediaGrid(
                            type: key,
                            list: list,
                            onOpen: store.setView,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
