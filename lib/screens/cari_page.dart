import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/manga_models.dart';
import '../data/media_models.dart';
import '../data/models.dart';
import '../services/sources/anilist.dart' show anilistFilterSections, anilistFind;
import '../services/sources/manga/hub.dart';
import '../services/sources/mangadex.dart' show mdFilterSections;
import '../services/anime.dart';
import '../state/app_store.dart';
import '../state/category_store.dart';
import '../state/repo_store.dart';
import '../state/search_model.dart';
import '../theme.dart';
import '../widgets/cat_pills.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import '../widgets/repo_browser.dart';
import '../widgets/search_results.dart';
import 'anime_detail_page.dart';
import 'manga_detail_page.dart';
import 'source_page.dart';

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
  String _mangaSite = kMangaDexKey; // web sumber manga (dipilih di Filter)

  bool get _hasTools => _cat == 'anime' || _cat == 'manga';
  List<String> get _curGenres => _genres[_cat] ?? const [];
  String get _curSort => _sorts[_cat] ?? 'match';
  bool _filteringOf(String k) =>
      (_genres[k] ?? const []).isNotEmpty || (_sorts[k] ?? 'match') != 'match';

  @override
  void initState() {
    super.initState();
    _run(); // langsung isi daftar terbaru anime dan manga
  }

  void _run() =>
      _model.run(_q, genres: _genres, sorts: _sorts, mangaSite: _mangaSite);

  void _setGenres(List<String> list) {
    setState(() => _genres[_cat] = list);
    _run();
  }

  Future<void> _openFilter() async {
    final cat = _cat;
    final r = await showModalBottomSheet<({List<String> genres, String site})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(
        title: cat == 'manga' ? 'Manga/Hwa/Hua' : 'Anime',
        sites: cat == 'manga' ? mangaSourceChoices() : const [],
        site: _mangaSite,
        load: (site) => cat != 'manga'
            ? anilistFilterSections()
            : site == kMangaDexKey
            ? mdFilterSections()
            : mangaGenreSections(site),
        selected: _genres[cat] ?? const [],
      ),
    );
    if (r == null || !mounted) return;
    setState(() {
      if (cat == 'manga') _mangaSite = r.site;
      _genres[cat] = r.genres;
    });
    _run();
  }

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

  void _openSource(String key) {
    final found = mangaSourceChoices().where((s) => s.key == key);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SourcePage(
          sourceKey: key,
          title: found.isEmpty ? key.replaceFirst('ts~', '') : found.first.name,
          store: widget.store,
        ),
      ),
    );
  }

  void _onMore(String v) {
    if (v == 'repo') {
      _deb?.cancel();
      RepoStore.instance.setMode(true);
    } else if (v == 'reload') {
      _run();
    } else if (v == 'clear') {
      setState(() {
        _genres[_cat] = [];
        _sorts[_cat] = 'match';
      });
      _run();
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
          fromCari: true,
          onBack: () => widget.store.setCariView(null),
        );
      }
      final openM = widget.store.cariManga;
      if (openM != null) {
        return MangaDetailPage(
          mid: openM,
          store: widget.store,
          fromCari: true,
          onBack: () => widget.store.setCariManga(null),
        );
      }
      return _body(context);
    },
  );

  Future<void> _open(SearchItem it) async {
    if (it.type == 'manga') {
      widget.store.setCariManga(it.id);
      return;
    }
    final aid = await _aidOf(it);
    if (aid != null) widget.store.setCariView(aid);
  }

  // dari daftar terbaru situs belum ada id AniList: cocokkan judulnya dulu
  Future<int?> _aidOf(SearchItem it) async {
    if (it.aid != null) return it.aid;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Membuka…'),
        duration: Duration(seconds: 1),
      ),
    );
    int? aid;
    try {
      final found = await anilistFind(it.title);
      aid = found.isEmpty ? null : found.first.aid;
    } catch (_) {
      aid = null;
    }
    if (!mounted) return null;
    if (aid == null) {
      messenger.showSnackBar(
        SnackBar(content: Text('Detail "${it.title}" tidak ketemu')),
      );
    }
    return aid;
  }

  // tahan lama cover: atur kategori, sekaligus masuk Koleksi
  Future<void> _hold(SearchItem it) async {
    final manga = it.type == 'manga';
    final aid = manga ? null : await _aidOf(it);
    if (!mounted || (!manga && aid == null)) return;
    final store = widget.store;
    bool isFav() => manga ? store.isFavManga(it.id) : store.isFav(aid!);
    final key = CategoryStore.keyOf(aid: aid, mid: manga ? it.id : null);
    final ids = await pickCategories(context, key, fresh: !isFav());
    if (ids == null || !mounted) return;
    CategoryStore.instance.setOf(key, ids);
    if (isFav()) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (manga) {
        final Manga m = await mangaDetail(it.id);
        if (!isFav()) store.toggleFavManga(m);
      } else {
        final a = await getAnimeDetail(aid!);
        if (!isFav()) store.toggleFav(a);
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Gagal menyimpan, coba lagi')),
      );
    }
  }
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
          if (_cat == 'manga')
            const PopupMenuItem<String>(
              value: 'repo',
              child: Text('Mode repo'),
            ),
          const PopupMenuItem<String>(
            value: 'reload',
            child: Text('Muat ulang daftar terbaru'),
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
      listenable: Listenable.merge([_model, RepoStore.instance]),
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
        // belum ada yang dicari: anime dan manga langsung tampil daftar terbaru,
        // jadi petunjuk "Ketik untuk mencari" cuma buat Video dan Foto
        final blank = _q.isEmpty && !_hasTools;
        final repo = _cat == 'manga' && RepoStore.instance.repoMode;

        return Column(
          children: [
            CatPills(cat: _cat, onChanged: (k) => setState(() => _cat = k)),
            if (repo)
              Expanded(child: RepoBrowser(onOpenSource: _openSource))
            else ...[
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
                  ? Center(
                      child: Text(
                        'Ketik untuk mencari.',
                        style: TextStyle(color: g.mu),
                      ),
                    )
                  : SearchResults(
                      type: _cat,
                      state: cur,
                      onOpen: _open,
                      onHold: _hold,
                      cols: widget.store.gridCari,
                      onMore: () => _model.loadMore(_cat),
                    ),
            ),
            ],
          ],
        );
      },
    );
  }
}

/// Lembar Filter (muncul dari bawah): daftar genre per kelompok + kolom cari genre.
class _FilterSheet extends StatefulWidget {
  final String title;
  final List<({String key, String name})> sites; // pilihan web sumber (kosong = bagian Sumber disembunyikan)
  final String site;
  final Future<Map<String, List<String>>> Function(String site) load;
  final List<String> selected;
  const _FilterSheet({
    required this.title,
    required this.sites,
    required this.site,
    required this.load,
    required this.selected,
  });

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Set<String> _sel = {...widget.selected};
  late String _site = widget.site;
  late Future<Map<String, List<String>>> _f = widget.load(_site);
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
                if (widget.sites.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Sumber',
                    style: TextStyle(
                      color: g.mu,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final x in widget.sites)
                        ChoiceChip(
                          label: Text(x.name),
                          selected: _site == x.key,
                          onSelected: (_) {
                            if (_site == x.key) return;
                            // tiap web punya daftar genre sendiri: pilihan lama dikosongkan
                            setState(() {
                              _site = x.key;
                              _sel.clear();
                              _f = widget.load(x.key);
                            });
                          },
                        ),
                    ],
                  ),
                ],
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
                                    setState(() => _f = widget.load(_site)),
                                child: const Text('Coba lagi'),
                              ),
                            ],
                          ),
                        );
                      }
                      if (data.isEmpty) {
                        return Center(
                          child: Text(
                            'Web ini belum punya filter genre.\nKetik judul, atau pakai urutan Populer/Terbaru di menu titik tiga.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: g.mu),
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
                      onPressed: () => Navigator.pop(context, (
                        genres: _sel.toList(),
                        site: _site,
                      )),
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
