import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../state/search_model.dart';
import '../theme.dart';
import '../widgets/cat_pills.dart';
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
                  ? Center(
                      child: Text(
                        'Ketik untuk mencari.',
                        style: TextStyle(color: g.mu),
                      ),
                    )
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
