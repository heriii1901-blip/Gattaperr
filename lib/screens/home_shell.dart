import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state/app_store.dart';
import '../widgets/add_dialog.dart';
import '../widgets/liquid_nav.dart';
import 'cari_page.dart';
import 'koleksi_page.dart';
import 'profil_page.dart';
import 'riwayat_page.dart';

class HomeShell extends StatefulWidget {
  final AppStore store;
  const HomeShell({super.key, required this.store});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _page = 0;

  static const _items = [
    NavItemData(kNameKoleksi, Icons.collections_bookmark_rounded),
    NavItemData('Riwayat', Icons.history_rounded),
    NavItemData('Cari', Icons.search_rounded),
    NavItemData('Profil', Icons.person_rounded),
  ];

  // pindah menu: tab Koleksi balik ke Anime, detail anime yang lagi terbuka ditutup
  void _go(int i) {
    if (i != _page) widget.store.setCat('anime');
    widget.store.setView(null);
    widget.store.setCariView(null);
    setState(() => _page = i);
  }

  // tombol + : tambah judul ke Koleksi
  void _add() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AddDialog(
        onSave: (t, n, s) {
          Navigator.of(ctx).pop();
          widget.store.save(t, n, s);
          widget.store.setCat(t);
          widget.store.setView(null);
          widget.store.setCariView(null);
          setState(() => _page = 0);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;

    return Scaffold(
      resizeToAvoidBottomInset: false, // keyboard nggak ndorong nav ke atas
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // layar diam: judul tetap, cuma isi tengah yang scroll
            Positioned.fill(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _items[_page].label,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  Expanded(
                    child: IndexedStack(
                      index: _page,
                      children: [
                        KoleksiPage(store: widget.store),
                        RiwayatPage(store: widget.store),
                        CariPage(store: widget.store),
                        ProfilPage(store: widget.store),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14 + bottomInset,
              child: LiquidNav(
                items: _items,
                index: _page,
                onChanged: _go,
                onAdd: _add,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
