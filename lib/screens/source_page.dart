import 'package:material_ui/material_ui.dart';

import '../data/media_models.dart';
import '../services/sources/manga/hub.dart';
import '../services/sources/mangadex.dart';
import '../state/app_store.dart';
import '../widgets/common.dart';
import 'manga_detail_page.dart';

Future<List<SearchItem>> _load(String key,
    {String q = '', String sort = 'popular', List<String> genres = const []}) {
  if (key != kMangaDexKey) {
    return mangaBrowse(key, q: q, sort: sort, genres: genres);
  }
  if (q.isEmpty && genres.isEmpty && sort == 'latest') return mdRecent();
  return mdFind(q,
      tags: genres, sort: sort == 'latest' ? 'newest' : sort, offset: 0);
}

void _push(BuildContext c, Widget page) =>
    Navigator.push(c, MaterialPageRoute(builder: (_) => page));

Widget _card(BuildContext c, AppStore store, SearchItem it) => InkWell(
  onTap: () => _push(
    c,
    Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: store,
          builder: (d, _) => MangaDetailPage(
            mid: it.id,
            store: store,
            fromCari: true,
            onBack: () => Navigator.pop(d),
          ),
        ),
      ),
    ),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: CoverBox(name: it.title, url: it.cover)),
      const SizedBox(height: 4),
      Text(it.title, maxLines: 2, overflow: TextOverflow.ellipsis),
    ],
  ),
);

Widget _status(AsyncSnapshot<List<SearchItem>> s) => Center(
  child: s.connectionState != ConnectionState.done
      ? const CircularProgressIndicator()
      : Text(s.hasError ? 'Gagal memuat sumber' : 'Tidak ada hasil'),
);

/// Source Feed: baris Terbaru dan Populer.
class SourcePage extends StatefulWidget {
  final String sourceKey, title;
  final AppStore store;
  const SourcePage(
      {super.key,
      required this.sourceKey,
      required this.title,
      required this.store});

  @override
  State<SourcePage> createState() => _SourcePageState();
}

class _SourcePageState extends State<SourcePage> {
  late final _latest = _load(widget.sourceKey, sort: 'latest');
  late final _popular = _load(widget.sourceKey);

  List<Widget> _row(String label, String sort, Future<List<SearchItem>> f) => [
    ListTile(
      title: Text(label),
      trailing: const Icon(Icons.arrow_forward_rounded),
      onTap: () => _push(
        context,
        SourceGridPage(
          sourceKey: widget.sourceKey,
          title: widget.title,
          store: widget.store,
          sort: sort,
        ),
      ),
    ),
    SizedBox(
      height: 210,
      child: FutureBuilder<List<SearchItem>>(
        future: f,
        builder: (context, s) {
          final l = s.data ?? const <SearchItem>[];
          if (l.isEmpty) return _status(s);
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: l.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (c, i) =>
                SizedBox(width: 115, child: _card(c, widget.store, l[i])),
          );
        },
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: ListView(
      children: [
        ..._row('Terbaru', 'latest', _latest),
        ..._row('Populer', 'popular', _popular),
      ],
    ),
  );
}

/// Grid satu sumber: cari, Populer, Terbaru, Filter.
class SourceGridPage extends StatefulWidget {
  final String sourceKey, title, sort;
  final AppStore store;
  const SourceGridPage(
      {super.key,
      required this.sourceKey,
      required this.title,
      required this.store,
      required this.sort});

  @override
  State<SourceGridPage> createState() => _SourceGridPageState();
}

class _SourceGridPageState extends State<SourceGridPage> {
  late String _sort = widget.sort;
  String _q = '';
  final _genres = <String>{};
  late Future<List<SearchItem>> _f = _get();

  Future<List<SearchItem>> _get() => _load(widget.sourceKey,
      q: _q, sort: _sort, genres: _genres.toList());

  void _reload() => setState(() {
    _f = _get();
  });

  Future<void> _filter() async {
    final sections = widget.sourceKey == kMangaDexKey
        ? mdFilterSections()
        : mangaGenreSections(widget.sourceKey);
    await showModalBottomSheet<void>(
      context: context,
      builder: (_) => FutureBuilder<Map<String, List<String>>>(
        future: sections,
        builder: (context, s) {
          final all = [...?s.data?.values.expand((x) => x)];
          if (all.isEmpty) {
            return Center(
              child: s.connectionState != ConnectionState.done
                  ? const CircularProgressIndicator()
                  : const Text('Sumber ini belum punya filter genre'),
            );
          }
          return StatefulBuilder(
            builder: (context, set) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final g in all)
                    FilterChip(
                      label: Text(g),
                      selected: _genres.contains(g),
                      onSelected: (v) =>
                          set(() => v ? _genres.add(g) : _genres.remove(g)),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (mounted) _reload();
  }

  Widget _chip(String label, String sort) => ChoiceChip(
    label: Text(label),
    selected: _sort == sort,
    onSelected: (_) {
      _sort = sort;
      _reload();
    },
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TextField(
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
            hintText: 'Cari di ${widget.title}…', border: InputBorder.none),
        onSubmitted: (v) {
          _q = v.trim();
          _reload();
        },
      ),
    ),
    body: Column(
      children: [
        Wrap(
          spacing: 8,
          children: [
            _chip('Populer', 'popular'),
            _chip('Terbaru', 'latest'),
            ActionChip(label: const Text('Filter'), onPressed: _filter),
          ],
        ),
        Expanded(
          child: FutureBuilder<List<SearchItem>>(
            future: _f,
            builder: (context, s) {
              final l = s.data ?? const <SearchItem>[];
              if (s.connectionState != ConnectionState.done || l.isEmpty) {
                return _status(s);
              }
              return GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: widget.store.gridCari,
                  childAspectRatio: .6,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: l.length,
                itemBuilder: (c, i) => _card(c, widget.store, l[i]),
              );
            },
          ),
        ),
      ],
    ),
  );
}
