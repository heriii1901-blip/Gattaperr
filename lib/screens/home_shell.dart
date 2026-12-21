import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../services/auto_backup.dart';
import '../state/app_store.dart';
import '../widgets/liquid_nav.dart';
import 'cari_page.dart';
import 'koleksi_page.dart';
import 'profil_page.dart';
import 'riwayat_page.dart';
import 'terbaru_page.dart';

class HomeShell extends StatefulWidget {
  final AppStore store;
  const HomeShell({super.key, required this.store});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _page = 0;
  int _seenGenre = 0;

  // menu yang dapat angka notif: Terbaru (isinya episode baru dari judul di Koleksi)
  static const _badgePage = 2;

  static const _items = [
    NavItemData(kNameKoleksi, Icons.collections_bookmark_rounded),
    NavItemData('Riwayat', Icons.history_rounded),
    NavItemData('Terbaru', Icons.new_releases_rounded),
    NavItemData('Cari', Icons.search_rounded),
    NavItemData('Profil', Icons.person_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _seenGenre = widget.store.genreSeq;
    widget.store.addListener(_onStore);
    WidgetsBinding.instance.addObserver(this);
    // cek episode baru pas app dibuka (maksimal sejam sekali), setelah layar pertama jadi
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.store.autoRefresh());
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // app ditutup / dikeluarkan ke latar belakang -> backup jalan sendiri
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      AutoBackup.save(widget.store);
    }
  }

  void _onStore() {
    if (!mounted) return;
    setState(() {
      // klik genre di halaman detail -> pindah ke menu Koleksi
      if (widget.store.genreSeq != _seenGenre) {
        _seenGenre = widget.store.genreSeq;
        _page = 0;
      }
    });
  }

  // pindah menu: tab Koleksi balik ke Anime, detail anime yang lagi terbuka ditutup
  void _go(int i) {
    if (i == _badgePage || _page == _badgePage) widget.store.markUpdatesSeen();
    if (i != _page) widget.store.setCat('anime');
    widget.store.setView(null);
    widget.store.setCariView(null);
    widget.store.setViewManga(null);
    widget.store.setCariManga(null);
    setState(() => _page = i);
  }

  // detail anime/manga lagi terbuka di halaman ini -> nav dan judul halaman disembunyikan
  bool get _detailOpen {
    final s = widget.store;
    return switch (_page) {
      0 => s.viewAid != null || s.viewManga != null,
      3 => s.cariAid != null || s.cariManga != null,
      _ => false,
    };
  }

  @override
  Widget build(BuildContext context) {
    final hideNav = _detailOpen;
    final bottomInset = MediaQuery.of(context).viewPadding.bottom;
    final unread = _page == _badgePage ? 0 : widget.store.unreadUpdates;
    final navItems = [
      for (final (i, it) in _items.indexed)
        i == _badgePage ? NavItemData(it.label, it.icon, badge: unread) : it,
    ];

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
                  // Koleksi bikin judul sendiri (soalnya ada tombol cari/urutkan/titik tiga)
                  // ukuran dan posisinya sama persis dengan judul Koleksi (padding 20,4,8,10 + tinggi 40)
                  if (_page != 0 && !hideNav)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 8, 10),
                      child: SizedBox(
                        height: 40,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _items[_page].label,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: IndexedStack(
                      index: _page,
                      children: [
                        KoleksiPage(store: widget.store),
                        RiwayatPage(store: widget.store),
                        TerbaruPage(store: widget.store),
                        CariPage(store: widget.store),
                        ProfilPage(store: widget.store),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 10 + bottomInset,
              child: IgnorePointer(
                ignoring: hideNav,
                child: AnimatedSlide(
                  offset: hideNav ? const Offset(0, 1.6) : Offset.zero,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: LiquidNav(
                    items: navItems,
                    index: _page,
                    onChanged: _go,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
