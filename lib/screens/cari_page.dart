import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../state/search_model.dart';
import '../theme.dart';
import '../services/sources/otakudesu.dart';
import '../widgets/anime_card.dart';
import '../widgets/cat_pills.dart';
import '../widgets/common.dart';
import '../widgets/search_results.dart';
import 'anime_detail_page.dart';

const _debounce = Duration(
  milliseconds: 600,
); // setelah berhenti ngetik, pencarian jalan otomatis

/// Menu Cari: ketik judul -> cari anime (AniList), video (Dailymotion), foto (Wallhaven + Openverse)
/// sekaligus. Klik anime -> halaman detail.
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
  Future<List<OtakuLatest>>? _latest; // anime baru update dari scraper (tampil pas belum ngetik)
  String? _opening; // judul yang lagi dicocokin ke AniList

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
          padding: const EdgeInsets.fromLTRB(20, 4, 20, kNavSpace),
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
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                childAspectRatio: 2 / 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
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
    setState(() {
      _q = v;
      if (v.isNotEmpty)
        _cat = 'anime'; // tiap pencarian baru, arahkan ke tab utama
    });
    _model.run(v);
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
      return _body(context);
    },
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

        return Column(
          children: [
            CatPills(cat: _cat, onChanged: (k) => setState(() => _cat = k)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: TextField(
                controller: _ctl,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                onSubmitted: _onSubmit,
                decoration: InputDecoration(
                  hintText: 'Cari anime, video, foto…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _ctl.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: _clear,
                        ),
                  filled: true,
                  fillColor: g.sf,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: border(g.ln),
                  enabledBorder: border(g.ln),
                  focusedBorder: border(g.ac, 1.5),
                ),
              ),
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
              child: _q.isEmpty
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
                      onOpen: (it) => widget.store.setCariView(it.aid),
                    ),
            ),
          ],
        );
      },
    );
  }
}
