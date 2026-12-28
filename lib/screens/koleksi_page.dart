import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../state/category_store.dart';
import '../theme.dart';
import '../widgets/media_grid.dart';
import '../widgets/select_bar.dart';
import 'anime_detail_page.dart';
import 'manga_detail_page.dart';

/// Menu Koleksi: anime & manga favorit. Ada cari (judul atau genre), urutkan, dan titik tiga.
/// Tahan lama sebuah judul = mode seleksi (gaya Tachiyomi), lalu bisa dihapus.
/// Klik anime -> halaman detail. Tarik ke bawah (atau titik tiga > Perbarui) buat cek episode baru.
class KoleksiPage extends StatefulWidget {
  final AppStore store;
  const KoleksiPage({super.key, required this.store});

  @override
  State<KoleksiPage> createState() => _KoleksiPageState();
}

class _KoleksiPageState extends State<KoleksiPage>
    with TickerProviderStateMixin {
  // tab = kategori, urutannya diatur di Profil -> Pengaturan -> Kategori
  Map<String, String> get _tabs => {
    for (final c in CategoryStore.instance.list) c.id: c.name,
  };
  String _sig = '';
  static const _sorts = {
    'baru': 'Terakhir ditambahkan',
    'lama': 'Pertama ditambahkan',
    'az': 'Judul A-Z',
    'za': 'Judul Z-A',
  };

  final _field = TextEditingController();
  final Set<int> _sel = {}; // id judul yang lagi dipilih
  bool _searching = false;
  String _q = '';
  String _sort = 'baru';
  int _seenGenre = 0;
  late TabController _tc;

  @override
  void initState() {
    super.initState();
    _seenGenre = widget.store.genreSeq;
    _makeTabs();
    widget.store.addListener(_onStore);
    CategoryStore.instance.addListener(_onCategories);
  }

  void _makeTabs() {
    final keys = _tabs.keys.toList();
    final i = keys.indexOf(widget.store.cat);
    _sig = keys.join(',');
    _tc = TabController(
      length: keys.length,
      vsync: this,
      initialIndex: i < 0 ? 0 : i,
    );
    _tc.addListener(_onTab);
  }

  void _onCategories() {
    if (!mounted) return;
    setState(() {
      _sel.clear();
      if (_tabs.keys.join(',') != _sig) {
        final old = _tc;
        _makeTabs();
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    });
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    CategoryStore.instance.removeListener(_onCategories);
    _tc.dispose();
    _field.dispose();
    super.dispose();
  }

  // geser ke samping = ganti tab (Anime <-> Manga/Hwa/Hua)
  void _onTab() {
    final k = _tabs.keys.elementAt(_tc.index);
    if (k == widget.store.cat) return;
    setState(_sel.clear);
    widget.store.setCat(k);
  }

  // genre diklik dari halaman detail -> masuk ke kolom cari
  void _onStore() {
    final s = widget.store;
    if (!mounted) return;
    final ti = _tabs.keys.toList().indexOf(s.cat);
    if (ti >= 0 && ti != _tc.index) _tc.animateTo(ti);
    if (s.genreSeq == _seenGenre) return;
    _seenGenre = s.genreSeq;
    setState(() {
      _searching = true;
      _q = s.genreQuery;
      _sel.clear();
    });
    _field.value = TextEditingValue(
      text: s.genreQuery,
      selection: TextSelection.collapsed(offset: s.genreQuery.length),
    );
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

  void _toggleSel(CollectionItem d) {
    setState(() {
      if (!_sel.add(d.id)) _sel.remove(d.id);
    });
  }

  Future<void> _deleteSel() async {
    final ok = await confirmDelete(
      context,
      'Hapus ${_sel.length} judul dari $kNameKoleksi?',
    );
    if (!ok || !mounted) return;
    widget.store.removeItems({..._sel});
    setState(_sel.clear);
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
        .where(
          (d) =>
              (CategoryStore.isBuiltIn(key)
                  ? d.t == key
                  : CategoryStore.instance
                        .of(CategoryStore.keyOf(aid: d.aid, mid: d.mid))
                        .contains(key)) &&
              (q.isEmpty ||
                  d.n.toLowerCase().contains(q) ||
                  d.genres.any((x) => x.toLowerCase().contains(q))),
        )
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
    if (_sel.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: SelectBar(
          count: _sel.length,
          onClose: () => setState(_sel.clear),
          onAll: () => setState(
            () => _sel.addAll(
              _listFor(_tabs.keys.elementAt(_tc.index)).map((d) => d.id),
            ),
          ),
          onDelete: _deleteSel,
        ),
      );
    }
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
                        hintText: 'Cari judul atau genre...',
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
              itemBuilder: (_) => [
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
      final vm = store.viewManga;
      if (vm != null) {
        return MangaDetailPage(
          mid: vm,
          store: store,
          onBack: () => store.setViewManga(null),
        );
      }
      final g = GColors.of(context);
      return Column(
          children: [
            _header(context),
            if (store.refreshing) const LinearProgressIndicator(minHeight: 2),
            TabBar(
              key: ValueKey('bar:$_sig'),
              controller: _tc,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [for (final label in _tabs.values) Tab(text: label)],
              onTap: (i) {
                setState(_sel.clear);
                store.setCat(_tabs.keys.elementAt(i));
              },
            ),
            Expanded(
              child: TabBarView(
                key: ValueKey('view:$_sig'),
                controller: _tc,
                children: [
                  for (final key in _tabs.keys)
                    Builder(
                      builder: (_) {
                        final list = _listFor(key);
                        if (list.isEmpty) {
                          return Center(
                            child: Text(
                              _q.trim().isNotEmpty
                                  ? 'Nggak ketemu.'
                                  : 'Belum ada isinya.',
                              style: TextStyle(color: g.mu),
                            ),
                          );
                        }
                        return RefreshIndicator(
                          onRefresh: _refresh,
                          child: MediaGrid(
                            type: key == 'manga' ? 'manga' : 'anime',
                            list: list,
                            onOpen: store.setView,
                            onOpenManga: store.setViewManga,
                            selected: _sel,
                            onSelect: _toggleSel,
                            cols: store.gridKoleksi,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        );
    },
  );
}
