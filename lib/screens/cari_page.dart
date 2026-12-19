import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../services/sources/anilist.dart' show anilistFilterSections;
import '../services/sources/mangadex.dart' show mdFilterSections;
import '../services/sources/otakudesu.dart';
import '../state/app_store.dart';
import '../state/search_model.dart';
import '../theme.dart';
import '../widgets/anime_card.dart';
import '../widgets/cat_pills.dart';
import '../widgets/common.dart';
import '../widgets/media_grid.dart' show animeGridDelegate, gridColsMenuItems;
import '../widgets/search_results.dart';
import 'anime_detail_page.dart';
import 'manga_detail_page.dart';

const _debounce = Duration(
  milliseconds: 600,
); // setelah berhenti ngetik, pencarian jalan otomatis

const _kSorts = {
  'match': 'Paling cocok',
  'popular': 'Terpopuler',
  'score': 'Skor tertinggi',
  'newest': 'Terbaru',
};

const _hints = {
  'anime': 'Cari anime…',
  'manga': 'Cari manga, manhwa, manhua…',
  'video': 'Cari video…',
  'foto': 'Cari foto…',
};

/// Menu Cari: ketik judul atau pilih genre -> cari anime (AniList), manga/manhwa/manhua
/// (MangaDex), video (Dailymotion), foto (Wallhaven + Openverse).
class CariPage extends StatefulWidget {
  final AppStore store;
  const CariPage({super.key, required this.store});

  @override
  State<CariPage> createState() => _CariPageState();
}

class _CariPageState extends State<CariPage> {
  final _ctl = TextEditingController();
  final _model = SearchModel();
  Timer? _deb;
  String _cat = 'anime';
  String _q = ''; // kata yang benar-benar dicari
  // filter dan urutan disimpan per tab (anime dan manga punya daftar genre sendiri)
  final Map<String, List<String>> _genres = {'anime': [], 'manga': []};
  final Map<String, String> _sorts = {'anime': 'match', 'manga': 'match'};
  Future<List<OtakuLatest>>? _latest; // anime baru update (tampil pas belum ngetik)
  String? _opening; // judul yang lagi dicocokin ke AniList

  bool get _hasTools => _cat == 'anime' || _cat == 'manga';
  List<String> get _curGenres => _genres[_cat] ?? const [];
  String get _curSort => _sorts[_cat] ?? 'match';
  bool _filteringOf(String k) =>
      (_genres[k] ?? const []).isNotEmpty || (_sorts[k] ?? 'match') != 'match';

  @override
  void initState() {
    super.initState();
    _latest = otakudesuLatest();
  }

  Future<void> _reloadLatest() async {
    final f = otakudesuLatest();
    setState(() {
      _latest = f;
    });
    try {
      await f;
    } catch (_) {
      // errornya ditampilkan FutureBuilder
    }
  }

  void _run() => _model.run(_q, genres: _genres, sorts: _sorts);

  void _setGenres(List<String> list) {
    setState(() => _genres[_cat] = list);
    _run();
  }

  Future<void> _openFilter() async {
    final cat = _cat;
    final r = await showModalBottomSheet<List<String>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(
        title: cat == 'manga' ? 'Manga/Hwa/Hua' : 'Anime',
        load: cat == 'manga' ? mdFilterSections : anilistFilterSections,
        selected: _genres[cat] ?? const [],
      ),
    );
    if (r != null && mounted) _setGenres(r);
  }

  // klik anime di daftar baru update -> cocokin ke AniList -> buka detail
  Future<void> _openLatest(OtakuLatest it) async {
    if (_opening != null) return;
    setState(() => _opening = it.title);
    int? aid;
    try {
      aid = await otakudesuToAid(it.title);
    } catch (_) {
      aid = null;
    }
    if (!mounted) return;
    setState(() => _opening = null);
    if (aid != null) {
      widget.store.setCariView(aid);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anime ini nggak ketemu di AniList')),
      );
    }
  }

  Widget _latestView(GColors g) => FutureBuilder<List<OtakuLatest>>(
    future: _latest,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final list = snap.data;
      if (snap.hasError || list == null || list.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Gagal memuat anime terbaru.\nPastikan scraper lagi jalan.',
                textAlign: TextAlign.center,
                style: TextStyle(color: g.mu),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _reloadLatest,
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: _reloadLatest,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 4, 14, kNavSpace),
          children: [
            if (_opening != null) const LinearProgressIndicator(minHeight: 2),
            Padding(
              padding: const EdgeInsets.only(bottom: 10, top: 4),
              child: Text(
                'Baru update',
                style: TextStyle(
                  color: g.tx,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: animeGridDelegate(widget.store.gridCari),
              itemCount: list.length,
              itemBuilder: (_, i) => AnimeCard(
                title: list[i].title,
                cover: list[i].thumb,
                badge: list[i].episode,
                onTap: () => _openLatest(list[i]),
              ),
            ),
          ],
        ),
      );
    },
  );

  @override
  void dispose() {
    _deb?.cancel();
    _ctl.dispose();
    _model.dispose();
    super.dispose();
  }

  void _setQ(String v) {
    if (v == _q) return;
    setState(() => _q = v); // tab yang lagi dibuka tetap di tempat
    _run();
  }

  // Berhenti ngetik sebentar -> cari otomatis
  void _onChanged(String text) {
    setState(() {}); // refresh tombol hapus (x)
    _deb?.cancel();
    final v = text.trim();
    if (v.length < kMinChars) {
      _setQ('');
      return;
    }
    _deb = Timer(_debounce, () => _setQ(v));
  }

  // Enter = langsung cari tanpa nunggu jeda
  void _onSubmit(String text) {
    _deb?.cancel();
    final v = text.trim();
    if (v.length >= kMinChars) _setQ(v);
  }

  void _clear() {
    _deb?.cancel();
    _ctl.clear();
    _setQ('');
    setState(() {});
  }

  void _onMore(String v) {
    if (v == 'reload') {
      _reloadLatest();
    } else if (v == 'clear') {
      setState(() {
        _genres[_cat] = [];
        _sorts[_cat] = 'match';
      });
      _run();
    } else if (v.startsWith('cols:')) {
      widget.store.setGridCols('cari', int.parse(v.substring(5)));
    } else if (v.startsWith('sort:')) {
      setState(() => _sorts[_cat] = v.substring(5));
      _run();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final open = widget.store.cariAid;
      if (open != null) {
        return AnimeDetailPage(
          aid: open,
          store: widget.store,
          onBack: () => widget.store.setCariView(null),
        );
      }
      final openM = widget.store.cariManga;
      if (openM != null) {
        return MangaDetailPage(
          mid: openM,
          store: widget.store,
          onBack: () => widget.store.setCariManga(null),
        );
      }
      return _body(context);
    },
  );

  // tombol kecil di samping kolom cari (Filter + Lainnya), muncul di tab Anime dan Manga
  Widget _tools() => Row(
    key: const ValueKey('tools'),
    mainAxisSize: MainAxisSize.min,
    children: [
      const SizedBox(width: 4),
      IconButton(
        tooltip: 'Filter',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        icon: Badge(
          isLabelVisible: _curGenres.isNotEmpty,
          label: Text('${_curGenres.length}'),
          child: const Icon(Icons.filter_list_rounded),
        ),
        onPressed: _openFilter,
      ),
      PopupMenuButton<String>(
        tooltip: 'Lainnya',
        padding: EdgeInsets.zero,
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: _onMore,
        itemBuilder: (_) => [
          const PopupMenuItem<String>(
            enabled: false,
            child: Text('Urutkan hasil'),
          ),
          for (final e in _kSorts.entries)
            CheckedPopupMenuItem<String>(
              value: 'sort:${e.key}',
              checked: _curSort == e.key,
              child: Text(e.value),
            ),
          const PopupMenuDivider(),
          ...gridColsMenuItems(widget.store.gridCari),
          const PopupMenuDivider(),
          if (_cat == 'anime')
            const PopupMenuItem<String>(
              value: 'reload',
              child: Text('Muat ulang Baru update'),
            ),
          PopupMenuItem<String>(
            value: 'clear',
            enabled: _filteringOf(_cat),
            child: const Text('Hapus semua filter'),
          ),
        ],
      ),
    ],
  );

  Widget _body(BuildContext context) {
    final g = GColors.of(context);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: c, width: w),
    );

    return ListenableBuilder(
      listenable: _model,
      builder: (context, _) {
        final res = _model.res;
        final cur = res[_cat]!;
        final label = catOf(_cat).label.toLowerCase();
        // tab sekarang kosong tapi tab lain ada hasilnya -> tawarkan pindah
        final others =
            (_q.isNotEmpty &&
                cur.status == SearchStatus.done &&
                cur.items.isEmpty)
            ? kCats
                  .where((k) => k.key != _cat && res[k.key]!.items.isNotEmpty)
                  .toList()
            : <Cat>[];
        // belum ada yang dicari: anime tampil "Baru update", tab lain tampil petunjuk
        final blank = _q.isEmpty && !_filteringOf(_cat);

        return Column(
          children: [
            CatPills(cat: _cat, onChanged: (k) => setState(() => _cat = k)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctl,
                      textInputAction: TextInputAction.search,
                      onChanged: _onChanged,
                      onSubmitted: _onSubmit,
                      decoration: InputDecoration(
                        hintText: _hints[_cat] ?? 'Cari…',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _ctl.text.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: _clear,
                              ),
                        filled: true,
                        fillColor: g.sf,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 12,
                        ),
                        border: border(g.ln),
                        enabledBorder: border(g.ln),
                        focusedBorder: border(g.ac, 1.5),
                      ),
                    ),
                  ),
                  // pindah ke Video/Foto: tombol memudar, kolom cari melebar pelan-pelan
                  AnimatedSize(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.centerRight,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerRight,
                        children: [...previous, if (current != null) current],
                      ),
                      child: _hasTools
                          ? _tools()
                          : const SizedBox(key: ValueKey('none'), height: 40),
                    ),
                  ),
                ],
              ),
            ),
            // genre yang lagi dipilih, bisa dihapus satu-satu
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: (_hasTools && _curGenres.isNotEmpty)
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          children: [
                            for (final x in _curGenres)
                              InputChip(
                                label: Text(x),
                                visualDensity: VisualDensity.compact,
                                onDeleted: () =>
                                    _setGenres([..._curGenres]..remove(x)),
                              ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            if (others.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Gak ada di $label. Ketemu di:',
                      style: TextStyle(color: g.mu, fontSize: 13),
                    ),
                    for (final k in others)
                      ActionChip(
                        avatar: Icon(k.icon, size: 16),
                        label: Text('${k.label} (${res[k.key]!.items.length})'),
                        onPressed: () => setState(() => _cat = k.key),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: blank
                  ? (_cat == 'anime'
                        ? _latestView(g)
                        : Center(
                            child: Text(
                              'Ketik untuk mencari.',
                              style: TextStyle(color: g.mu),
                            ),
                          ))
                  : SearchResults(
                      type: _cat,
                      state: cur,
                      onOpen: (it) {
                        if (it.type == 'manga') {
                          widget.store.setCariManga(it.id);
                        } else {
                          widget.store.setCariView(it.aid);
                        }
                      },
                      cols: widget.store.gridCari,
                      onMore: () => _model.loadMore(_cat),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Lembar Filter (muncul dari bawah): daftar genre per kelompok + kolom cari genre.
class _FilterSheet extends StatefulWidget {
  final String title;
  final Future<Map<String, List<String>>> Function() load;
  final List<String> selected;
  const _FilterSheet({
    required this.title,
    required this.load,
    required this.selected,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Set<String> _sel = {...widget.selected};
  late Future<Map<String, List<String>>> _f = widget.load();
  String _find = '';

  List<Widget> _section(GColors g, String name, List<String> list) {
    if (list.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Text(
          name,
          style: TextStyle(
            color: g.mu,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final x in list)
            FilterChip(
              label: Text(x),
              selected: _sel.contains(x),
              onSelected: (v) {
                setState(() {
                  if (v) {
                    _sel.add(x);
                  } else {
                    _sel.remove(x);
                  }
                });
              },
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final g = GColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * .72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Filter ${widget.title}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (v) => setState(() => _find = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Cari genre…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    filled: true,
                    fillColor: g.sf,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: g.ln),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: FutureBuilder<Map<String, List<String>>>(
                    future: _f,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final data = snap.data;
                      if (snap.hasError || data == null) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Gagal memuat daftar genre.',
                                style: TextStyle(color: g.mu),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                onPressed: () =>
                                    setState(() => _f = widget.load()),
                                child: const Text('Coba lagi'),
                              ),
                            ],
                          ),
                        );
                      }
                      return ListView(
                        children: [
                          for (final e in data.entries)
                            ..._section(
                              g,
                              e.key,
                              e.value
                                  .where(
                                    (x) =>
                                        _find.isEmpty ||
                                        x.toLowerCase().contains(_find),
                                  )
                                  .toList(),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    TextButton(
                      onPressed: _sel.isEmpty ? null : () => setState(_sel.clear),
                      child: const Text('Reset'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, _sel.toList()),
                      child: Text(
                        _sel.isEmpty ? 'Terapkan' : 'Terapkan (${_sel.length})',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
